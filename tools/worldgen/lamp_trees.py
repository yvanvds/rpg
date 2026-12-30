"""The lamp trees along the well travelled roads (#458; docs/design/world-building.md, "The lamp trees"), for build_groves.py. It needs scipy.

Mages bred them, and people plant them where they are of use: at the gates of the cities and towns, along the main roads there, at even distances that grow until there are none any more, where such a
road meets another, and at its bridges and fords. They come last, when all else stands, so nothing moves for them: each stands between the trees that there are, a few metres on where its own place is taken.

data/world/groves.json says it under "lamps": which roads they stand "along" (by their importance), the "step" from one to the next at a gate and at the end of their "reach", which is so many metres
of road from a city and from a town; how far "off" the edge of the road; the "kinds" with how common each is, and which of them stand at the gates, the forks and the water ("sound"). Everything
follows from the places and the seed.
"""

import heapq

import numpy as np
from scipy.spatial import cKDTree

import build_meadows
import build_trees
import groves
import roads
import settlements

STEEPEST = 28.0  # degrees of the ground
AT_GATE = 5.0  # metres before the end of a road at a settlement
BY_WATER = 3.0  # metres from the ends of a ford or a bridge
MOVES = (0.0, 1.5, -1.5, 3.0, -3.0, 4.5, -4.5, 6.0, -6.0, 8.0, -8.0)  # metres along the road that one can stand from its place, the first that is good
FARTHER = (0.0, 0.5, 1.0)  # and from the road
CROWNS = (0.75, 0.42)  # of the crown of a tree beside it that a lamp keeps free of; the second where a wood has no better place
BY_ROAD = 0.25  # metres from the edge of any road to its free ground
BY_CAVE = 8.0  # and from the middle of the mouth of a cave
APART = 0.6  # of the step: the least from one to another, where roads part
AT_FORK = 14.0  # metres round a fork in which there is a place for one
OF_ITS_OWN = 0.45  # metres from a lamp to what stands or lies beside it
SAME_NODE = 6.0  # metres: ends of roads that are so near are one fork


class Lamps:
    """Finds places for them on the land of the [builder] (build_groves.Builder), along the roads [ways], as roads.read() has them, between what there is: its [places], how far the [crowns] reach and how
    much [free] ground each has."""

    def __init__(self, builder, ways, places, crowns, free):
        self.builder, self.ways, self.how = builder, ways, builder.settings["lamps"]
        self.seed = builder.settings["seed"]
        near = cKDTree(np.concatenate([line[:, :2] for road, line in ways if road["importance"] in self.how["along"]] or [np.zeros((1, 2))])).query(places)[0] < 30.0
        self.trees, self.crowns, self.free = cKDTree(places[near]) if near.any() else None, crowns[near], free[near]
        self.most = float(np.maximum(self.crowns, self.free).max(initial=0.0)) + OF_ITS_OWN + 1.0
        self.names, self.lands = list(builder.kinds), {}
        # Of each: the number of its kind, x, height, z, slope, size, turn; and why it is there. And of those for which there was no room: why it would be there, x, z.
        self.found, self.why, self.left_out = [], [], []

    def all(self):
        """(The number of the kind of each, x, height, z, slope, size, turn), and what each stands at."""
        self._nodes()
        # The gates and all that has a place of its own first: the others go between them.
        stretches = [(road, line, self._fixed(road, line, i)) for i, (road, line) in enumerate(self.ways) if road["importance"] in self.how["along"]]
        for road, line, fixed in stretches:
            self._between(line, fixed, *self._near(road, line))
        return np.array(self.found, np.float64).reshape(-1, 7), self.why

    # -- The roads -----------------------------------------------------------------------

    def _nodes(self):
        """The forks and the ends of the roads, and how far each is from a gate along the roads that have lamps, against how far those of that gate reach."""
        kinds = {place["id"]: place.get("kind") for place in self.builder.layout.get("settlements", [])}
        ends = np.array([line[at, :2] for _, line in self.ways for at in (0, -1)]).reshape(-1, 2)
        self.node, self.at = np.full(len(ends), -1), []
        for i, end in enumerate(ends):
            if self.node[i] < 0:
                self.node[(np.hypot(*(ends - end).T) < SAME_NODE) & (self.node < 0)] = len(self.at)
                self.at.append(end)
        self.far = {kind: np.full(len(self.at), np.inf) for kind in self.how["reach"]}
        self.gates = set()
        next_to = [[] for _ in self.at]
        for i, (road, line) in enumerate(self.ways):
            if road["importance"] in self.how["along"]:
                one, other, long = self.node[2 * i], self.node[2 * i + 1], _length(line)[-1]
                next_to[one].append((other, long))
                next_to[other].append((one, long))
                for node, id in ((one, road.get("from")), (other, road.get("to"))):
                    if kinds.get(id) in self.far:
                        self.far[kinds[id]][node] = 0.0
                        self.gates.add(node)
        for far in self.far.values():
            queue = [(0.0, node) for node in np.flatnonzero(far == 0.0)]
            while queue:
                away, node = heapq.heappop(queue)
                if away > far[node]:
                    continue
                for other, long in next_to[node]:
                    if away + long < far[other]:
                        far[other] = away + long
                        heapq.heappush(queue, (far[other], other))

    def _near(self, road, line):
        """How far each point of a road is on its way out of the reach of the nearest gate: 0 at that, 1 where there are no more lamps; and how far it is along the road."""
        i = next(i for i, (other, _) in enumerate(self.ways) if other is road)
        length = _length(line)
        out = np.full(len(line), np.inf)
        for kind, reach in self.how["reach"].items():
            far = self.far[kind]
            out = np.minimum(out, np.minimum(far[self.node[2 * i]] + length, far[self.node[2 * i + 1]] + length[-1] - length) / reach)
        return out, length

    def _fixed(self, road, line, i):
        """Puts those of a road that have a place of their own, and returns how far along it each such place is."""
        length, fixed = _length(line), []
        out = self._near(road, line)[0]
        for end, at, node in ((0, 0.0, self.node[2 * i]), (-1, length[-1], self.node[2 * i + 1])):
            if node in self.gates:
                at = min(AT_GATE, 0.4 * length[-1]) if end == 0 else max(length[-1] - AT_GATE, 0.6 * length[-1])
                for side in (1, -1):
                    self._beside(line, length, at, side, self.how["step"][0], "gate", other_side=False)
                fixed.append(at)
            elif self._is_fork(node):
                self._at_fork(node)
                fixed.append(at)
        for crossing in road.get("crossings", []):
            at = length[np.hypot(*(line[:, :2] - crossing["at"]).T).argmin()]
            half = crossing["span"] / 2 + BY_WATER
            large = crossing["kind"] == "bridge" or crossing["over"] == "river"
            if not large and out[np.searchsorted(length, at)] >= 1.0:
                continue
            side = 1 if groves.chance_at(self.seed, "lamp_side", *crossing["at"]).random() < 0.5 else -1
            # Before the water and behind it, across from each other; at a brook that one steps through only one.
            for way, side in ((-1, side), (1, -side)) if large else ((-1, side),):
                if 0.0 < at + way * half < length[-1]:
                    self._beside(line, length, at + way * half, side, self.how["step"][0], crossing["kind"])
                    fixed.append(at + way * half)
        return sorted(fixed)

    def _is_fork(self, node):
        """Whether roads meet there, not only a road and a path."""
        return sum(self.node[2 * i + end] == node for i, (road, _) in enumerate(self.ways) for end in (0, 1) if road["importance"] != "path") > 2

    def _between(self, line, fixed, out, length):
        """Puts lamps along a road between the [fixed] ones, at even distances."""
        least, most = self.how["step"]
        dense = np.where(out < 1.0, 1.0 / (least + (most - least) * np.clip(out, 0.0, 1.0)), 0.0)
        count = np.concatenate([[0.0], np.cumsum(0.5 * (dense[1:] + dense[:-1]) * np.diff(length))])
        chance = groves.chance_at(self.seed, "lamps", *line[0, :2])
        in_turn, side = chance.random() < 0.6, 1 if chance.random() < 0.5 else -1
        ends = [0.0, *fixed, length[-1]]
        number = 0
        for a, b in zip(ends[:-1], ends[1:]):
            from_a, to_b = a in fixed, b in fixed
            inside = (length >= a) & (length <= b)
            if b - a < least or not dense[inside].any():
                continue
            first, last = np.interp((a, b), length, count)
            is_dark = (dense[inside] == 0.0).any()
            places = []
            if from_a and to_b and not is_dark:
                gaps = max(int(round(last - first)), 1)
                places = first + (last - first) * np.arange(1, gaps) / gaps
            elif not from_a and not to_b:
                # Between two places where only the surface changes.
                places = np.arange(first + 0.5, last, 1.0) if not is_dark else []
            else:
                # From where it is lit, out into the dark; from both sides when that lies between.
                dark = np.flatnonzero(inside & (dense == 0.0))
                middle = count[dark[0]] if is_dark else last if from_a else first
                places = np.concatenate([np.arange(first + 1.0, middle + 1e-6) if from_a else [], np.arange(last - 1.0, middle - 1e-6, -1.0)[::-1] if to_b else []])
            for at in places:
                # The count stands still where it is dark, so it is looked up among the lit places.
                along = np.interp(at, count[inside & (dense > 0.0)], length[inside & (dense > 0.0)])
                self._beside(line, length, along, side if not in_turn or number % 2 == 0 else -side, 1.0 / max(np.interp(along, length, dense), 1.0 / most), "road")
                number += 1

    # -- One ----------------------------------------------------------------------------------

    def _beside(self, line, length, along, side, step, why, other_side=True):
        """Puts one beside the road, so many metres along it, on that side or, when there is no room, on the other."""
        chance = groves.chance_at(self.seed, "lamp", *(np.interp(along, length, line[:, i]) for i in range(2)))
        kind, size, turn, off = self._which(chance, why)
        for crown in CROWNS:
            for which in (side, -side) if other_side else (side,):
                for move in MOVES:
                    if not 0.5 < along + move < length[-1] - 0.5:
                        continue
                    x, z, wide = (np.interp(along + move, length, line[:, i]) for i in (roads.X, roads.Z, roads.WIDTH))
                    ahead, behind = ([np.interp(along + move + more, length, line[:, i]) for i in range(2)] for more in (2.0, -2.0))
                    way = np.subtract(ahead, behind)
                    way /= max(np.hypot(*way), 1e-9)
                    for farther in FARTHER:
                        away = wide / 2 + off + farther
                        if self._put(x - which * way[1] * away, z + which * way[0] * away, kind, size, turn, crown, APART * step if why == "road" else 3.0, why):
                            return
        self.left_out.append((why, *(float(np.interp(along, length, line[:, i])) for i in range(2))))

    def _at_fork(self, node):
        """One where roads meet, in the widest corner between them. A fork has it once, whichever of its roads comes first."""
        x, z = self.at[node]
        if any(why == "fork" and np.hypot(one[1] - x, one[3] - z) < AT_FORK + 1.0 for one, why in zip(self.found, self.why)):
            return
        chance = groves.chance_at(self.seed, "lamp", x, z)
        kind, size, turn, off = self._which(chance, "fork")
        out, round_it = (some.ravel() for some in np.meshgrid(np.arange(2.5, AT_FORK, 0.5), np.linspace(0.0, 2.0 * np.pi, 32, endpoint=False), indexing="ij"))
        px, pz = x + out * np.cos(round_it), z + out * np.sin(round_it)
        beside = self.builder.roads.beside(px, pz, 8.0)
        # As near as can be to the middle of the fork, off all its roads.
        for crown in CROWNS:
            for i in np.argsort(out + 0.8 * np.maximum(2.2 - beside, 0.0), kind="stable"):
                if beside[i] > off and self._put(px[i], pz[i], kind, size, turn, crown, 6.0, "fork"):
                    return
        self.left_out.append(("fork", x, z))

    def _which(self, chance, why):
        """(The kind of one, its size, its turn, how far off the road it stands)."""
        common = self.how["kinds"]
        which, large, turn, off = chance.random(4)
        name = groves.pick(common if why == "road" else {kind: common[kind] for kind in self.how["sound"]}, which)
        least, most = self.builder.kinds[name]["size"]
        return name, least + (most - least) * large, 2.0 * np.pi * turn, self.how["off"][0] + (self.how["off"][1] - self.how["off"][0]) * off

    def _put(self, x, z, kind, size, turn, crown, apart, why):
        px, pz = np.array([x]), np.array([z])
        if self.found and min(np.hypot(one[1] - x, one[3] - z) for one in self.found) < apart:
            return False
        if self.trees is not None:
            near = np.array(self.trees.query_ball_point((x, z), self.most), int)
            if len(near) and (np.hypot(*(self.trees.data[near] - (x, z)).T) < np.maximum(crown * self.crowns[near], self.free[near]) + OF_ITS_OWN).any():
                return False
        side = build_meadows.PIECE * self.builder.tiles.pixel
        corner = (float(np.floor(x / side) * side), float(np.floor(z / side) * side))
        if corner not in self.lands:
            self.lands[corner] = build_meadows.Land(self.builder.tiles, corner)
        land = self.lands[corner]
        slope = land.at(land.slope, px, pz)[0]
        if slope > STEEPEST or not self._is_firm(px, pz, land.at(land.height, px, pz), self.builder.kinds[kind]["free"] * size):
            return False
        self.found.append((self.names.index(kind), x, land.at(land.height, px, pz)[0], z, slope, size, turn))
        self.why.append(why)
        return True


    def _is_firm(self, x, z, height, free):
        """Whether it is dry there, beside all roads and in no settlement. Not as Builder.may_stand() has it, by which trees keep some way off from a town, more here and less there: a gate has a lamp."""
        builder = self.builder
        if height[0] < max(builder.painter.lake_level_at(x, z)[0] + build_trees.OVER_LAKE, builder.painter.sea_level + build_trees.OVER_SEA):
            return False
        if builder.water.beside(x, z, build_trees.NEAR_LINE)[0] < free + build_trees.BY_WATER or builder.roads.beside(x, z, build_trees.NEAR_LINE)[0] < free + BY_ROAD:
            return False
        at = float(x[0]), float(z[0])
        for place in builder.layout.get("settlements", []):
            if not place.get("underground") and (settlements.inside(at, place["outline"]) if "outline" in place else np.hypot(at[0] - place["at"][0], at[1] - place["at"][1]) < place["radius"] + free):
                return False
        return all(np.hypot(at[0] - cave["mouth"][0], at[1] - cave["mouth"][1]) > BY_CAVE for cave in builder.caves)


def _length(line):
    return np.concatenate([[0.0], np.cumsum(np.hypot(np.diff(line[:, 0]), np.diff(line[:, 1])))])

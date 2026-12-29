"""The magical trees of the open land (#456; docs/design/world-building.md, "The magical trees"), for build_groves.py. It needs scipy.

They come last, when all else stands, and nothing moves for them. Each stands alone, in the open or among a few others, beside a road: from there nothing is between it and who goes by, no tree and no
hill, and it turns its side to them. data/world/groves.json says under "magical" of each sort: its "region", its "kinds" and how common each is, their "count", how many metres they are "apart" and "from_road",
the "steepest" ground, how many metres round them are "clear" of the crowns of others, and lines that they are "near", the nearer the better, and "within" how many metres. Those under "named" have a name, and each
stands at the first good place from where it was put. Everything follows from the places and the seed.
"""

import numpy as np
from scipy.spatial import cKDTree

import build_meadows
import hollows
import stands

OWN = 456  # Its chances are of its own.
PITCH = 22.0  # metres from place to place that is looked at
NAMED_WITHIN = 260.0  # metres that one with a name can stand from where it was put
NEARER = 2.2  # how much better a place is right on a line than at the end of its reach
EYES, SEEN = 1.6, 3.5  # metres above the road and above the foot of the tree between which nothing is in the way
CLEAR_VIEW = 0.6  # of its crown that a tree beside the view keeps free of it
HIDES = 1.2  # metres: a narrower crown hides nothing
STANDS_BACK = 20.0  # metres from one with a name to where the walk's list of places has one stand, or as far as the road


class Lone:
    """Finds places for them on the land of the [builder] (build_groves.Builder), beside the [ways], an array of x and z along the roads, between the trees that there are: their [places], how far their
    [crowns] reach and how much [free] ground they have."""

    def __init__(self, builder, ways, places, crowns, free):
        self.builder, self.ways, self.places, self.crowns, self.free = builder, ways, places, crowns, free
        self.settings, self.road = builder.settings, cKDTree(ways)
        self.trees = cKDTree(places)
        self.high = cKDTree(places[crowns > HIDES])
        self.high_crowns = crowns[crowns > HIDES]
        self.lands, self.found, self.named = {}, [], []

    def all(self):
        """(The number of the kind of each, x, height, z, slope, size, turn), and what is known of those with a name."""
        for number, (id, how) in enumerate(self.settings["magical"].items()):
            chance = np.random.default_rng([self.settings["seed"], OWN, number])
            steps = np.arange(-self.builder.half + PITCH, self.builder.half - PITCH, PITCH)
            x, z = (some.ravel() for some in np.meshgrid(steps, steps))
            x, z, luck = x + PITCH * (chance.random(len(x)) - 0.5), z + PITCH * (chance.random(len(z)) - 0.5), chance.random(len(x))
            region = [i for i, (region, _) in enumerate(self.builder.meadows.names, 1) if region == how["region"]]
            off = self.road.query(np.column_stack([x, z]))[0]
            good = np.isin(self.builder.meadows.at(x, z), region) & (off > how["from_road"][0]) & (off < how["from_road"][1])
            x, z, luck = x[good], z[good], luck[good]
            strength = -np.log(-np.log(np.clip(luck, 1e-9, 1.0 - 1e-9)))
            for near in how["near"]:
                line = np.array(near["line"], np.float64)
                away = hollows._to_lines(np.column_stack([x, z]), line[:-1], line[1:]).min(axis=1)
                strength += NEARER * np.clip(1.0 - away / near["within"], 0.0, 1.0)
            mine = []
            for one in self.settings["named"]:
                if one["kind"] in how["kinds"]:
                    away = np.hypot(x - one["at"][0], z - one["at"][1])
                    place = next((i for i in np.argsort(away) if away[i] < NAMED_WITHIN and self._fits(how, x[i], z[i], one["kind"], one["size"])), None)
                    if place is None:
                        raise stands.SettingsError(f"groves.json: there is no room for the tree {one['id']} within {NAMED_WITHIN:.0f} m of {one['at']}")
                    mine.append((x[place], z[place]))
                    self._put(x[place], z[place], one["kind"], one["size"])
                    self.named.append({"forest": how["region"], **{key: one[key] for key in ("id", "name", "why", "kind")}, "x": round(float(x[place]), 2), "z": round(float(z[place]), 2), "from": self._seen_from(x[place], z[place])})
            kinds, common, last = list(how["kinds"]), np.array(list(how["kinds"].values()), np.float64), None
            for i in np.argsort(-strength, kind="stable"):
                if len(mine) >= how["count"]:
                    break
                if mine and np.hypot(*(np.array(mine) - (x[i], z[i])).T).min() < how["apart"]:
                    continue
                # Not the same shape twice in a row.
                left = common * [kind != last or len(kinds) == 1 for kind in kinds]
                kind = kinds[int(np.searchsorted(np.cumsum(left) / left.sum(), chance.random()))]
                least, most = self.builder.kinds[kind]["size"]
                size = least + (most - least) * chance.random()
                if self._fits(how, x[i], z[i], kind, size):
                    self._put(x[i], z[i], kind, size)
                    mine.append((x[i], z[i]))
                    last = kind
        return np.array(self.found, np.float64).reshape(-1, 7), self.named

    def _land(self, x, z):
        side = build_meadows.PIECE * self.builder.tiles.pixel
        corner = (float(np.floor(x / side) * side), float(np.floor(z / side) * side))
        if corner not in self.lands:
            self.lands[corner] = build_meadows.Land(self.builder.tiles, corner)
        return self.lands[corner]

    def _fits(self, how, x, z, kind, size):
        builder, land, at = self.builder, self._land(x, z), np.array([x, z])
        px, pz, about = np.array([x]), np.array([z]), builder.kinds[kind]
        if land.at(land.slope, px, pz)[0] > how["steepest"] or not builder.is_free(px, pz)[0] or not builder.may_stand(land, px, pz, np.array([about["free"] * size + 0.5]))[0]:
            return False
        near = np.array(self.trees.query_ball_point(at, how["clear"] + self.crowns.max()), int)
        if (np.hypot(*(self.places[near] - at).T) < np.maximum(self.crowns[near] + how["clear"], self.free[near] + about["free"] * size)).any():
            return False
        # From the nearest place on the road.
        road = self.ways[self.road.query(at)[1]]
        far = float(np.hypot(*(road - at)))
        between = np.array(self.high.query_ball_point((road + at) / 2.0, far / 2.0 + self.high_crowns.max(initial=0.0)), int)
        if len(between) and (hollows._to_lines(self.high.data[between], at[None], road[None])[:, 0] < CLEAR_VIEW * self.high_crowns[between]).any():
            return False
        share = np.linspace(0.0, 1.0, 12)
        ground = builder.seen(builder.lie, road[0] + share * (x - road[0]), road[1] + share * (z - road[1]), 1)
        return bool((ground < ground[0] + EYES + share * (ground[-1] + SEEN - ground[0] - EYES)).all())

    def _put(self, x, z, kind, size):
        road, land = self.ways[self.road.query((x, z))[1]], self._land(x, z)
        px, pz = np.array([x]), np.array([z])
        # Its machine lies along its x: that is across the way to the road.
        turn = np.pi / 2.0 - np.arctan2(road[1] - z, road[0] - x)
        self.found.append((list(self.builder.kinds).index(kind), x, land.at(land.height, px, pz)[0], z, land.at(land.slope, px, pz)[0], size, turn))

    def _seen_from(self, x, z):
        road = self.ways[self.road.query((x, z))[1]]
        far = float(np.hypot(road[0] - x, road[1] - z))
        share = min(1.0, STANDS_BACK / far)
        return [round(float(x + share * (road[0] - x)), 1), round(float(z + share * (road[1] - z)), 1)]

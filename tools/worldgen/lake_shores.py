"""What stands and lies round the small lakes (#443; docs/design/world-building.md, "The small lakes"), for build_trees.py.

The forests grow as if there were no lake (climbs.py, as_it_was()). Then, at each small lake:

- the wood opens: what stands in the water goes, and so do the trees within a few metres of the shore, here more and there less;
- trees that like the water stand there, by the kind of the lake ("trees" and "each" in small_lakes.json), in groups with open shore between them, and one on each islet. Those that lean
  do so over the water. By a lake in open land they are a set of their own, with the colours of the forest that OPEN_LAND names;
- and trunks lie in it ("fallen", "lies"), their foot on the shore.

A lake has draws of its own, by its id: another lake, or another forest, changes nothing here. It needs scipy.
"""

import zlib

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

import fallen
import noise
import stands
from noise import smoothstep

OPEN_LAND = ("lakesides", "brookwood")  # the set of the trees by the lakes that are in no forest, and the palette of its leaves
LOW = 1.0  # metres from its trunk that a tree reaches at least; what reaches less stands nearer to the water
LOW_STAYS = 0.8  # metres from the shore from where on that does
UNEVEN = 24.0  # metres from an open stretch of shore to the next
AT_SHORE, FARTHEST = 0.9, 6.5  # metres from the water where the new trees stand
LEANS_OVER = 2.6  # and those that lean over it, at most
LEANS = {"oak_leaning": -66.0, "birch_leaning": -55.0, "fir_leaning": 82.0}  # degrees: which way a tree leans that is not turned, as its scene has it
OVER = 0.1  # metres above the water that its foot is at least
GROUPS, IN_GROUPS = 21.0, 0.5  # metres from a group of them to the next, and how much of the shore those cover
PITCH = 1.7  # metres between the places that are tried
ROOM = 0.7  # metres between the feet of two trees through which one walks
FOREST_NEAR, IN_FOREST = 45.0, 5  # metres round a lake, and so many trees there, by which it lies in a forest
OF_ISLET = 0.55  # of the way from the middle of an islet to its shore that its tree stands at most
TRIES = 14
LAPS = 0.3  # metres of a trunk under the water where it ends, at least
OVER_GROUND = 0.6  # metres that it may lie above the ground beside the water
BY_BROOK = 5.0  # metres from where a brook comes in or goes out that it lies at least


class Round:
    """The ground round a lake as stands.Land has it: [height], [slope] and the [causes] of fallen.py, at a [grid]."""

    at = stands.Land.at

    def __init__(self, tiles, grid):
        self.grid = grid
        self.height = np.nan_to_num(tiles.read(grid), nan=-1000.0).astype(np.float64)
        self.slope = np.degrees(np.arctan(np.hypot(*np.gradient(self.height, grid.pixel))))


def _of_kind(settings, lake):
    return settings["kinds"][lake["kind"]]


def _seed(seed, lake):
    return [seed, 443, zlib.crc32(lake["id"].encode())]


def clear(built, settings, seed, x, z, reach):
    """Which of the trees at [x] and [z], that need [reach] metres round them, stay where the wood opens round the lakes that are [built]."""
    stays = np.ones(len(x), bool)
    for number, (here,), inside in built.near(x, z):
        lake = built.lakes[number]
        least, most = _of_kind(settings, lake)["opens"]
        uneven = np.clip(0.5 + 1.5 * noise.fractal(x[here], z[here], seed, f"opens_{lake['id']}", UNEVEN, 2), 0.0, 1.0)
        opens = np.where(reach[here] < LOW, LOW_STAYS, least + (most - least) * uneven)
        stays[here] &= -inside > opens
    return stays


def not_in_water(built, starts, ends, wide):
    """Which of the trunks and stones from [starts] to [ends], so [wide] to both sides, do not reach into a lake."""
    stays = np.ones(len(starts), bool)
    for share in np.linspace(0.0, 1.0, 7):
        at = starts + share * (ends - starts)
        for _, (here,), inside in built.near(at[:, 0], at[:, 1]):
            stays[here] &= -inside > wide[here] + 0.3
    return stays


def plant(lake, settings, land, kinds, seed, standing, reach, may_stand):
    """The stands.Trees of a [lake] of the built ones, on that [land], of the [kinds] of forests.json. [standing] are the places of the trees that are there, which have [reach] metres round
    them; [may_stand](x, z, free) says where one can."""
    of_kind, names = _of_kind(settings, lake), list(kinds)
    nothing = stands.Trees(*(np.zeros(0) for _ in range(2)), np.zeros(0, np.int64), np.zeros(0))
    if not of_kind["trees"] or not of_kind["each"]:
        return nothing
    inside, grid = lake["inside"], lake["grid"]
    chance = np.random.default_rng(_seed(seed, lake))
    count = int(np.ceil((grid.count - 1) * grid.pixel / PITCH))
    drawn = chance.random((count, count, 5))
    x, z = grid.x0 + (np.arange(count) + drawn[..., 0]) * PITCH, grid.z0 + (np.arange(count)[:, None] + drawn[..., 1]) * PITCH
    x, z, drawn = x.ravel(), z.ravel(), drawn.reshape(-1, 5)
    out = -land.at(inside, x, z)
    near = np.flatnonzero((out > AT_SHORE) & (out < FARTHEST))
    x, z, out, drawn = x[near], z[near], out[near], drawn[near]
    common = np.array(list(of_kind["trees"].values()), np.float64)
    kind = np.searchsorted(np.cumsum(common) / common.sum(), drawn[:, 2] * 0.999999)
    kind = np.array([names.index(name) for name in of_kind["trees"]])[kind]
    leaning = np.isin(kind, [names.index(name) for name in LEANS if name in names])
    least, most, free, crown = (np.array([value(kinds[name]) for name in names])[kind] for value in (lambda one: one["size"][0], lambda one: one["size"][1], lambda one: one["free"], lambda one: one["crown"]))
    size = least + (most - least) * drawn[:, 3]
    # Those that come first: in the groups, and on the islets, which have one each.
    group = smoothstep((noise.fractal(x, z, seed, f"shore_{lake['id']}", GROUPS, 2) + stands.below(IN_GROUPS)) / 0.12 + 0.5)
    first = drawn[:, 4] * (0.04 + group)
    shore = np.count_nonzero((inside > 0.0) & (ndimage.minimum_filter(inside, 3) <= 0.0)) * grid.pixel
    wanted = int(np.floor(of_kind["each"] * shore / 10.0 + chance.random()))
    of_islet = np.full(len(x), -1)
    dry, islets = ndimage.label(inside <= 0.0)
    whole = dry[0, 0]
    for islet in range(1, islets + 1):
        if islet == whole:
            continue
        away = ndimage.map_coordinates((dry == islet).astype(np.float64), [(z - grid.z0) / grid.pixel, (x - grid.x0) / grid.pixel], order=0)
        on = away > 0.5
        of_islet[on] = islet
        middle = out == out[on].max(initial=-1.0)
        first[on & middle] = 10.0
    good = land.at(land.height, x, z) > lake["level"] + OVER
    good &= may_stand(x, z, free * size)
    good &= ~leaning | (out < LEANS_OVER) | (of_islet >= 0)
    taken = cKDTree(standing) if len(standing) else None
    found = []
    for i in np.argsort(-first, kind="stable"):
        if len(found) >= wanted and first[i] < 10.0:
            break
        if not good[i]:
            continue
        mine = free[i] * size[i]
        if taken is not None:
            beside = taken.query_ball_point([x[i], z[i]], mine + float(reach.max(initial=0.0)) + ROOM)
            if any(np.hypot(*(standing[one] - (x[i], z[i]))) < mine + reach[one] + ROOM for one in beside):
                continue
        # Those of a group stand close, but not in each other.
        if any(np.hypot(x[i] - x[one], z[i] - z[one]) < max(mine + free[one] * size[one] + ROOM, 0.42 * (crown[i] * size[i] + crown[one] * size[one])) for one in found):
            continue
        found.append(i)
    found = np.array(found, np.int64)
    if not len(found):
        return nothing
    south, east = np.gradient(inside, grid.pixel)
    turn = np.full(len(found), np.nan)
    for i, one in enumerate(found):
        if leaning[one]:
            to_water = np.degrees(np.arctan2(land.at(south, x[one:one + 1], z[one:one + 1])[0], land.at(east, x[one:one + 1], z[one:one + 1])[0]))
            turn[i] = np.radians((LEANS[names[kind[one]]] - to_water - 25.0 + 50.0 * drawn[one, 0]) % 360.0)
    return stands.Trees(x[found], z[found], kind[found].astype(np.int64), size[found], turn)


def lay(lake, settings, land, pieces, seed, trees, reach, may_lie):
    """What lies in a [lake]: the numbers of the kinds in [pieces], those of fallen.json, and their fallen.NUMBERS. [trees] are the places of all that stands, with [reach] metres round them."""
    of_kind, names = _of_kind(settings, lake), list(pieces)
    inside, grid = lake["inside"], lake["grid"]
    chance = np.random.default_rng([*_seed(seed, lake), 1])
    kinds, numbers = [], []
    at_shore = np.argwhere((inside < -0.5) & (inside > -2.2))
    shore = np.count_nonzero((inside > 0.0) & (ndimage.minimum_filter(inside, 3) <= 0.0)) * grid.pixel
    count = int(np.floor(of_kind["lies"] * shore / 100.0 + chance.random())) if of_kind["fallen"] else 0
    south, east = np.gradient(ndimage.gaussian_filter(inside, 1.5), grid.pixel)
    standing = cKDTree(trees) if len(trees) else None
    lies = []
    common = np.array(list(of_kind["fallen"].values()), np.float64)
    mouths = [np.array(place) for place in [lake["outlet"], *lake.get("inlets", [])] if len(place)]
    for _ in range(count):
        for _ in range(TRIES):
            name = list(of_kind["fallen"])[chance.choice(len(common), p=common / common.sum())]
            size = chance.uniform(0.78, 1.05)
            row, column = at_shore[chance.integers(len(at_shore))]
            foot = np.array([grid.x0 + column * grid.pixel, grid.z0 + row * grid.pixel]) + chance.uniform(-0.8, 0.8, 2)
            way = np.arctan2(south[row, column], east[row, column]) + np.radians(chance.normal() * 28.0)
            long, wide = pieces[name]["long"][1] * size, pieces[name]["wide"] * size
            along = np.linspace(0.0, long, max(int(long), 4))
            line = foot + along[:, None] * (np.cos(way), np.sin(way))
            in_it = land.at(inside, line[:, 0], line[:, 1])
            ground = land.at(land.height, line[:, 0], line[:, 1])
            if in_it[-1] < 1.0 or (in_it > 0.0).sum() < 0.4 * len(along):
                continue
            # From its foot down to its top, that rests on the bed or lies in the water.
            start = ground[0] + 0.55 * wide
            end = max(ground[-1] + 0.3 * wide, lake["level"] - LAPS - 0.4 * wide)
            height = start + (end - start) * along / long
            if (height < ground - 0.35 * wide).any() or (height - ground)[in_it <= 0.0].max(initial=0.0) > OVER_GROUND or not may_lie(line[:, 0], line[:, 1]).all():
                continue
            if mouths and min(np.hypot(*(line - mouth).T).min() for mouth in mouths) < BY_BROOK:
                continue
            if standing is not None:
                near = standing.query_ball_point(line, wide + float(reach.max(initial=0.0)))
                if any(np.hypot(*(trees[one] - place)) < wide + 0.6 * reach[one] + 0.2 for place, some in zip(line, near) for one in some):
                    continue
            if any(np.hypot(*(line[:, None] - other[None]).reshape(-1, 2).T).min() < 2.5 for other in lies):
                continue
            ahead = np.array([np.cos(way), (end - start) / long, np.sin(way)])
            ahead /= np.linalg.norm(ahead)
            up = np.array([0.0, 1.0, 0.0]) - ahead * ahead[1]
            up /= np.linalg.norm(up)
            kinds.append(names.index(name))
            numbers.append([foot[0], start, foot[1], size, *fallen._quaternion(np.column_stack([ahead, up, np.cross(ahead, up)])), chance.uniform(*pieces[name]["high"]),
                            chance.uniform(0.6, 0.9), chance.uniform(0.35, 0.8), 1.0])
            lies.append(line)
            break
    return np.array(kinds, np.int64), np.array(numbers, np.float64).reshape(-1, fallen.NUMBERS)

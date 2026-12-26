"""How a wide river falls where it is steep (build_water.py, #374; docs/design/world-building.md, "The rapids of the wide
rivers"): over and between boulders that stand in it, in white water, with waves that stand still and dark tongues where it runs deep.

A river of more than 10 m wide is too wide for the ledges of torrents.py, which would be a row of weirs there. Its surface has vertices half
a metre apart instead. The boulders lie in groups, beside a way that winds through them and stays free. How the water runs round
all that is worked out (shallow.py): so it piles up before a boulder, falls away beside it and is white behind it, where it falls fast into slower
water. The foam comes from there, and drifts down the river and thins out.

At either end it goes over into the river's own surface as a torrent does (ribbons.py). It has the vertices of a brook.
"""

import numpy as np
from scipy import ndimage

import noise
import shallow
import streams
import torrents
from noise import smoothstep
from ribbons import ALL_THERE, COMES, GOES, IN_BED
from streams import LEVEL, STEP, WIDTH

OPEN = 0.005  # metres above the ground: an edge as high as that ends in the open
PIXEL = 0.5  # metres between its vertices
FINE = 0.25  # and between the places where the water is worked out
BESIDE = 3.0  # metres past the edge of the water that both go on
ROCKY = (0.025, 0.075)  # tangents: from where it is rapids, and where it wholly is

# Its boulders: metres from group to group, at least and at most; how many are in one at most; half as wide as one is, in metres: the
# largest of a group, and what is left of that for each of the others.
GROUPS, IN_GROUP = (5.0, 11.0), 6
LARGE, SMALLER = (0.8, 2.3), (0.35, 0.85)
STANDS_OUT = (0.15, 1.35)  # metres that the top of the largest is above the water
FREE = (0.08, 1.0)  # the way through that has none, to either side: this part of the river's width, and metres more
WINDS = (32.0, 0.28)  # that way winds, in waves of so many metres, by up to this part of the width to either side
SUNKEN = 0.02  # for each m² of rapids, a boulder just under the water
AT_BANK = 0.55  # for each metre of a bank, a stone there
WET = 0.3  # metres above the water that a large one is wet

# How the water runs.
ROUGH, ROUGH_ROCKS = 0.05, 0.075  # Manning's number for a calm river, and where it is wholly rapids
SECONDS, MEAN_OF = 45.0, 10.0
SLOWER = 0.5  # how much slower a calm river is at its banks than in its middle (build_water.py)
MOST = 0.85  # metres that the water is higher or lower than the river's level at most
HOLDS = (0.8, 0.5, 1.8)  # m/s that the current has beside a stone at most: up to so many metres from it, and any speed from so many on
THIN = 0.22  # metres of water over a stone: with less that comes out of the water
STEEPEST = 0.75  # tangent of its surface, but for the river's own fall
UNDER_BANK = 0.08  # metres that it stays below the top of its bank

# The waves that stand in it, behind each other: the fastest and the slowest water that they stand in, in m/s, and how high they are.
WAVES_IN, WAVE_HIGH = (1.6, 3.6), 0.2
WAVES_LONG = (3.0, 6.5)  # metres from crest to crest
DRIFTS = 4.5  # metres in which the foam gets less by two thirds


def _blur(values, metres, pixel=FINE):
    return ndimage.gaussian_filter(values, metres / pixel, mode="nearest")


def stretches(level, width):
    """The parts of a river that have rapids, as torrents.stretches() gives those that are torrents: [level] and [width] at each torrents.FINE metres."""
    fall = torrents.fall_of(level)
    fall[width <= torrents.WIDEST] = 0.0
    steep = np.flatnonzero(fall > torrents.CALM)
    found = []
    for part in np.split(steep, np.flatnonzero(np.diff(steep) > torrents.ENDS_AFTER / torrents.FINE) + 1):
        if (fall[part] > torrents.FARTHER_DOWN[0]).sum() * torrents.FINE >= torrents.FARTHER_DOWN[1]:
            found.append((float(part[0] * torrents.FINE), float(part[-1] * torrents.FINE)))
    return found


class Rapids:
    """The rapids of the river [name] along [line], its points STEP metres apart (x, z, level, width, depth), which runs by [flow] in
    m/s, on the [ground] of [grid]. [calm] are places in which nothing stands and the water is as it was, as where a brook
    comes in: (x, z, metres)."""

    def __init__(self, ground, grid, name, line, flow, calm, fastest, far):
        self.name = name
        self.random = np.random.default_rng([int(abs(v) * 100) for v in line[-1, :2]])
        long = (len(line) - 1) * STEP
        half = line[:, WIDTH].max() / 2
        self.s = np.linspace(0.0, long, round(long / FINE) + 1)
        aside = round((half + BESIDE) / PIXEL) * PIXEL
        self.a = np.linspace(-aside, aside, round(2 * aside / FINE) + 1)
        points = np.arange(len(line)) * STEP
        self.level, self.half = np.interp(self.s, points, line[:, LEVEL]), np.interp(self.s, points, line[:, WIDTH]) / 2
        middle = np.stack([torrents.on_line(line[:, i], self.s) for i in (0, 1)], axis=1)
        way = np.gradient(middle, axis=0)
        self.way = way / np.hypot(*way.T)[:, None]
        self.across = np.stack([-self.way[:, 1], self.way[:, 0]], axis=1)
        places = middle[:, None] + self.a[None, :, None] * self.across[:, None]
        self.bed = streams.heights_at(ground, (places[..., 1].ravel() - grid.z0) / grid.pixel, (places[..., 0].ravel() - grid.x0) / grid.pixel).reshape(places.shape[:2])
        self.places = places
        fall = ndimage.gaussian_filter1d(-np.gradient(self.level, FINE), 5.0 / FINE, mode="nearest")
        self.is_steep = smoothstep((fall - ROCKY[0]) / (ROCKY[1] - ROCKY[0]))
        # Not in the metres in which it goes over into the river.
        end = np.minimum(self.s, long - self.s)
        self.is_steep *= smoothstep((end - COMES - GOES) / 6.0)
        self.free = np.ones(self.bed.shape)
        for x, z, metres in calm:
            self.free *= smoothstep(np.hypot(places[..., 0] - x, places[..., 1] - z) / metres - 1.0)
        self._find_banks()
        self._lay_stones()
        self._run(np.interp(self.s, points, np.hypot(*flow.T)), fastest)
        self._make_mesh(line, flow, far)

    def _find_banks(self):
        """Where the water ends at either side at most: at the top of its bank. Outside that it is a wall."""
        above = self.bed - self.level[:, None]
        self.inside = np.ones(self.bed.shape, bool)
        self.bank = np.full((len(self.s), 2), np.inf)
        middle = len(self.a) // 2
        for i, columns in enumerate((np.arange(middle, -1, -1), np.arange(middle, len(self.a)))):
            of_side = np.where(np.abs(self.a[columns]) > 0.6 * self.half[:, None], above[:, columns], -np.inf)
            # The first top that is high enough, or the highest there is.
            top = np.maximum.accumulate(of_side, axis=1)
            falls = (of_side < top - 0.03) & (top > 0.05)
            last = np.where(falls.any(axis=1), falls.argmax(axis=1), len(columns))
            for row in range(len(self.s)):
                self.inside[row, columns[last[row]:]] = False
                self.bank[row, i] = top[row, min(last[row], len(columns) - 1)]

    def _on(self, values, s, a):
        """[values] at metres along it and aside."""
        return ndimage.map_coordinates(values, [np.atleast_1d(s) / FINE, (np.atleast_1d(a) - self.a[0]) / FINE], order=1, mode="nearest")

    def _lay_stones(self):
        """[stones]: metres along and aside, half as wide as it is each way and high, how it is turned, and the height of its top."""
        random, found = self.random, []
        wide = 2 * self.half.mean()
        winds = noise.fractal(self.s / WINDS[0], np.full(len(self.s), 0.5), 1, "rapids " + self.name, 1.0, 2)
        self.free_way = 2 * self.half * WINDS[1] * np.clip(2.2 * winds, -1.0, 1.0)

        def clear(s, a, size, more=0.0):
            """Whether a stone there leaves the way free, and the places that stay calm."""
            i = int(np.clip(s / FINE, 0, len(self.s) - 1))
            return abs(a - self.free_way[i]) > FREE[0] * 2 * self.half[i] + FREE[1] + size + more and self._on(self.free, s, a)[0] > 0.6

        def put(s, a, size, out, flat=1.0):
            i = int(np.clip(s / FINE, 0, len(self.s) - 1))
            bed, level = self._on(self.bed, s, a)[0], self.level[i]
            sizes = size * random.uniform([0.95, 0.8], [1.4, 1.1])
            # From in the bed to its top, but no pillar.
            high = 0.6 * (level + out - bed + 0.3)
            high = np.clip(high, 0.5 * size, 1.15 * size * flat)
            top = min(level + out, bed + 1.75 * high)
            found.append((s, a, sizes[0], high, sizes[1], random.uniform(0.0, 2 * np.pi), top))

        long, middles = self.s[-1], []
        for _ in range(4000):
            s, a = random.uniform(0.0, long), random.uniform(-1.0, 1.0)
            i = int(s / FINE)
            a *= self.half[i] - 0.5
            size = (LARGE[0] + (LARGE[1] - LARGE[0]) * random.uniform() ** 1.6) * (0.75 + 0.25 * min(wide / 24.0, 1.2))
            apart = random.uniform(*GROUPS)
            if random.uniform() > self.is_steep[i] or not clear(s, a, size) or any(np.hypot(s - m[0], (a - m[1]) * 1.2) < apart for m in middles):
                continue
            middles.append((s, a))
            out = random.uniform(*STANDS_OUT) * (0.3 + 0.7 * size / LARGE[1])
            put(s, a, size, out)
            group = [(s, a, size)]
            # Some stand alone.
            for _ in range(int(random.triangular(0, 0.5, IN_GROUP))):
                of = group[random.integers(len(group))]
                smaller = of[2] * random.uniform(*SMALLER)
                angle, away = random.uniform(0.0, 2 * np.pi), (of[2] + smaller) * random.uniform(0.8, 1.25)
                place = (of[0] + away * np.cos(angle), of[1] + away * np.sin(angle), smaller)
                if not clear(*place) or any(np.hypot(place[0] - g[0], place[1] - g[1]) < 0.72 * (g[2] + smaller) for g in group):
                    continue
                group.append(place)
                put(*place, random.uniform(-0.25, 0.8) * out)
        self.groups = middles
        # Boulders just under the water.
        for _ in range(random.poisson(SUNKEN * float((self.is_steep * 2 * self.half).sum()) * FINE)):
            s, a = random.uniform(0.0, long), random.uniform(-1.0, 1.0)
            i = int(s / FINE)
            a *= self.half[i] - 2.0
            size = random.uniform(0.8, 1.5)
            if random.uniform() < self.is_steep[i] and clear(s, a, size, -0.6):
                put(s, a, size, -random.uniform(0.12, 0.5))
        # And the smaller ones along its banks, now many and now none.
        for side in (-1.0, 1.0):
            many = np.clip(0.9 + 2.2 * noise.fractal(self.s / 9.0, np.full(len(self.s), side + 3.5), 1, "bank " + self.name, 1.0, 2), 0.0, 2.0)
            for i in np.flatnonzero(random.uniform(0.0, 1.0, len(self.s)) < AT_BANK * FINE * many * np.minimum(1.6 * self.is_steep, 1.0)):
                size = float(np.clip(0.36 * np.exp(0.5 * random.normal()), 0.16, 1.1))
                a = side * (self.half[i] + random.uniform(-2.0, 1.4))
                if self._on(self.free, self.s[i], a)[0] < 0.6:
                    continue
                ground = self._on(self.bed, self.s[i], a)[0]
                high = size * random.uniform(0.6, 0.9)
                sizes = size * random.uniform([0.9, 0.8], [1.4, 1.1])
                found.append((self.s[i], a, sizes[0], high, sizes[1], random.uniform(0.0, 2 * np.pi), ground + 1.15 * high))
        self.stones = np.array(found).reshape(-1, 7)

    def _run(self, speed, fastest):
        """The water: its [surface], the way it runs ([down] and [aside]), and its [foam]."""
        bed = self.bed.copy()
        s, a = np.meshgrid(self.s, self.a, indexing="ij")
        rock = np.full(bed.shape, -np.inf)
        for along, off, one, high, other, turn, top in self.stones:
            reach = max(one, other)
            here = np.s_[max(int((along - reach) / FINE), 0):int((along + reach) / FINE) + 2, max(int((off - reach - self.a[0]) / FINE), 0):max(int((off + reach - self.a[0]) / FINE) + 2, 0)]
            x, z = s[here] - along, a[here] - off
            x, z = (np.cos(turn) * x + np.sin(turn) * z) / one / 0.86, (np.cos(turn) * z - np.sin(turn) * x) / other / 0.86
            away = x ** 2 + z ** 2
            rock[here] = np.maximum(rock[here], np.where(away < 1.0, top - 0.85 * high + 0.85 * high * np.sqrt(np.maximum(1.0 - away, 0.0)), -np.inf))
        self.rock = rock
        bed = np.maximum(bed, rock)
        walled = np.where(self.inside, bed, np.maximum(bed, self.level[:, None] + 3.0))
        level = np.repeat(self.level[:, None], len(self.a), axis=1)
        under = np.maximum(level[0] - walled[0], 0.0)
        into = speed.mean() * under
        rough = ROUGH + (ROUGH_ROCKS - ROUGH) * self.is_steep[:, None]
        surface, down, aside = shallow.run(walled, level, into, np.broadcast_to(rough, bed.shape).copy(), FINE, SECONDS, MEAN_OF)
        # What runs over a stone in a thin sheet would look like glass on it.
        wet = (surface - walled > np.where(rock > self.bed, THIN, 0.04)) & self.inside
        self.wet = wet

        def under_stones(values):
            """Goes on under the stones as it is round them."""
            for metres in (0.4, 1.0, 3.0):
                near = _blur(wet.astype(float), metres)
                values = np.where(wet, values, _blur(np.where(wet, values, 0.0), metres) / np.maximum(near, 1e-9))
                wet_now = near > 0.05
                if wet_now.all():
                    break
            return values

        off = np.where(wet, surface - level, 0.0)
        mean = ndimage.gaussian_filter1d((off * wet).sum(axis=1) / wet.sum(axis=1), 6.0 / FINE, mode="nearest")
        off = under_stones(off - mean[:, None])
        steep = _blur(np.repeat(self.is_steep[:, None], len(self.a), axis=1), 2.0)
        waves, crest = self._standing(np.hypot(down, aside), under_stones)
        # Nowhere steeper than this, and without corners.
        reach = np.arange(-8, 9) * FINE
        cone = STEEPEST * np.hypot(reach[:, None], reach)
        limit = _blur(ndimage.grey_erosion(MOST * np.tanh((off + waves) / MOST), structure=-cone, mode="nearest"), 0.3)
        # Not over its banks, and as it was where a brook comes in.
        limit = limit * steep_to_ends(self.s)[:, None] * self.free
        near_bank = np.where(self.a[None, :] < 0, self.bank[:, :1], self.bank[:, 1:]) - UNDER_BANK
        from_bank = np.maximum(self.half[:, None] + 1.0 - np.abs(self.a), 0.0)
        self.surface = level + np.minimum(limit, np.maximum(near_bank, 0.0) + 0.35 * from_bank)
        self._foam(down, aside, crest, steep)
        # The current, for who swims in it: no faster than any river, and slow beside a stone, or it would hold them in a gap that
        # is too narrow for them.
        down, aside = under_stones(down), under_stones(aside)
        fast = np.hypot(down, aside)
        from_stone = ndimage.distance_transform_edt(~np.isfinite(rock) | wet) * FINE
        most = HOLDS[0] + (fastest - HOLDS[0]) * smoothstep((from_stone - HOLDS[1]) / (HOLDS[2] - HOLDS[1]))
        kept = most * np.tanh(fast / most) / np.maximum(fast, 1e-6)
        self.down, self.aside = down * kept, aside * kept

    def _standing(self, speed, under_stones):
        """The waves that stand where it runs fast, one behind the other: (how high the water is in them, and how much of a crest it is)."""
        s, a = np.meshgrid(self.s, self.a, indexing="ij")
        speed = under_stones(speed)
        # As long as a wave is that runs up the river as fast as the water comes down: there, where it runs fastest.
        fastest = ndimage.gaussian_filter1d(np.quantile(speed, 0.8, axis=1), 3.0 / FINE, mode="nearest")
        long = np.repeat(np.clip(2 * np.pi * fastest ** 2 / shallow.G, *WAVES_LONG)[:, None], len(self.a), axis=1)
        phase = np.cumsum(2 * np.pi / long, axis=0) * FINE
        phase += 4.5 * noise.fractal(s / 11.0, a / 8.0, 1, "waves " + self.name, 1.0, 2)
        mask = np.clip(0.55 + 1.5 * noise.fractal(s / 8.0 + 40.0, a / 5.0, 1, "where waves " + self.name, 1.0, 2), 0.0, 1.3)
        high = WAVE_HIGH * mask * smoothstep((_blur(speed, 0.8) - WAVES_IN[0]) / (WAVES_IN[1] - WAVES_IN[0])) * _blur(self.wet.astype(float), 0.8)
        high *= smoothstep(1.6 * _blur(np.repeat(self.is_steep[:, None], len(self.a), axis=1), 3.0))
        # Pointed crests and round hollows.
        shape = np.cos(phase) + 0.28 * np.cos(2 * phase)
        return high * shape, high / WAVE_HIGH * np.clip(shape, 0.0, None)

    def _foam(self, down, aside, crest, steep):
        """[foam], from 0 to 1: it comes where fast water runs into slower water, behind the boulders and from the crests, and drifts on."""
        speed = np.hypot(down, aside)
        slower = -(down * np.gradient(speed, FINE, axis=0) + aside * np.gradient(speed, FINE, axis=1)) / np.maximum(speed, 0.6)
        wet = self.wet
        rim = np.where(wet, _blur((~wet & np.isfinite(self.rock)).astype(float), 0.35), 0.0)
        comes = 0.7 * np.clip(slower - 0.35, 0.0, 3.0) + 1.3 * rim + 0.9 * np.clip(crest - 0.6, 0.0, 1.0)
        comes = _blur(np.where(wet, comes, 0.0), 0.25) * steep
        foam = np.zeros(wet.shape)
        columns = np.arange(len(self.a), dtype=float)
        drift = np.clip(np.where(wet, aside, 0.0) / np.maximum(np.abs(np.where(wet, down, 1.0)), 0.8), -1.0, 1.0)
        keeps = np.exp(-FINE / DRIFTS)
        for row in range(1, len(self.s)):
            before = np.interp(columns - drift[row], columns, foam[row - 1])
            before[1:-1] = 0.94 * before[1:-1] + 0.03 * (before[2:] + before[:-2])
            foam[row] = before * keeps + comes[row] * FINE
        self.foam = 1.0 - np.exp(-1.5 * _blur(foam, 0.25))

    def _make_mesh(self, line, flow, far):
        """Its vertices, each second place along and aside, and which squares between them have water."""
        some = np.s_[::round(PIXEL / FINE), ::round(PIXEL / FINE)]
        surface, ground = self.surface[some], self.bed[some]
        s, a = self.s[::round(PIXEL / FINE)], self.a[::round(PIXEL / FINE)]
        ends = steep_to_ends(self.s)[:, None]
        points = np.arange(len(line)) * STEP
        of_river = np.interp(self.s, points, np.hypot(*flow.T))[:, None] * (1.0 - SLOWER * np.minimum(np.abs(self.a) / self.half[:, None], 1.0) ** 2)
        down, aside = of_river + ends * (self.down - of_river), ends * self.aside
        way, across = self.way[:, None], self.across[:, None]
        self.flow = (down[..., None] * way + aside[..., None] * across)[some]
        falls, leans = np.gradient(self.surface, FINE, axis=0), np.gradient(self.surface, FINE, axis=1)
        east, south = np.moveaxis(-falls[..., None] * way - leans[..., None] * across, -1, 0)
        normals = np.stack([east, np.ones(east.shape), south], axis=-1)[some]
        self.normals = normals / np.linalg.norm(normals, axis=-1)[..., None]
        places = self.places[some]
        # Outside its bank, and where a brook comes in and there is none, it goes down into the ground.
        outside = ~self.inside[some]
        outside[:, [0, -1]] = True
        surface = np.where(outside, np.minimum(surface, ground - IN_BED), surface)
        self.vertices = np.stack([places[..., 0], surface, places[..., 1]], axis=-1)
        shape, long = surface.shape, self.s[-1]

        def everywhere(values):
            return np.repeat(np.asarray(values)[:, None], shape[1], axis=1)

        wide = 2 * self.half[::round(PIXEL / FINE)]
        gone = np.maximum(1.0 - np.minimum(s, long - s) / GOES, ALL_THERE)
        self.course = np.stack([np.full(shape, far), everywhere(wide), surface - ground], axis=-1)
        # Less than 0 of a torrent: that is how much of a rapid it is.
        self.joins = np.stack([everywhere(gone), np.ones(shape), -np.repeat(ends, len(self.a), axis=1)[some], (self.foam * ends)[some]], axis=-1)
        self.along = np.stack([everywhere(s), np.repeat(a[None], shape[0], axis=0) * 2 / wide[:, None]], axis=-1)
        wet = (surface > ground) & self.inside[some]
        self.cells = wet[:-1, :-1] | wet[:-1, 1:] | wet[1:, :-1] | wet[1:, 1:]
        # Where it ends in the open: on the outside of what is drawn it has to lie in the ground.
        around = np.zeros(shape, int)
        for i in (0, 1):
            for k in (0, 1):
                around[i:shape[0] - 1 + i, k:shape[1] - 1 + k] += self.cells
        edge = (around > 0) & (around < 4)
        edge[[0, -1]] = False
        self.open = places[edge & (surface > ground + OPEN)]
        middle = shape[1] // 2
        self.dry = places[:, middle][surface[:, middle] <= ground[:, middle]]

    def boulders(self, moss_at):
        """Its stones, torrents.STONE numbers each."""
        along, aside, one, high, other, turn, top = self.stones.T
        count, random = len(along), self.random
        places = np.stack([self._on(self.places[..., i], along, aside) for i in (0, 1)], axis=1)
        way = np.stack([np.interp(along, self.s, self.way[:, i]) for i in (0, 1)], axis=1)
        # They are turned from the way of the river there.
        turn = -turn - np.arctan2(way[:, 1], way[:, 0])
        lean = random.normal(0.0, 0.2, (count, 2)) + 0.06 * way
        transform = torrents.lying(np.stack([places[:, 0], top - 0.85 * high, places[:, 1]], axis=1), np.stack([one, high, other], axis=1), turn, lean)
        water = self._on(self.surface, along, aside)
        return np.column_stack([transform, water, random.uniform(0.0, 1.0, count), moss_at(places), WET * np.clip(one, 0.3, 1.0)])


def steep_to_ends(s):
    """0 where it goes over into the river, and 1 where it doesn't."""
    return smoothstep((np.minimum(s, s[-1] - s) - COMES - GOES) / 10.0)


def make(rapids, side, size):
    """A mesh of all the [rapids] in each square of [side] metres, as ribbons.make() gives them."""
    for one in rapids:
        shape = one.vertices.shape[:2]
        number = np.arange(shape[0] * shape[1]).reshape(shape)
        rows, columns = np.nonzero(one.cells)
        a = number[rows, columns]
        # Clockwise from above, as the other water. The right side of a river comes last across.
        triangles = np.stack([a, a + shape[1], a + shape[1] + 1, a, a + shape[1] + 1, a + 1], axis=1)
        square = np.floor((one.vertices[rows, columns][:, [0, 2]] + size / 2) / side).astype(int)
        for column, row in np.unique(square, axis=0):
            corner = [column * side - size / 2, row * side - size / 2]
            used, mine = np.unique(triangles[(square == (column, row)).all(axis=1)], return_inverse=True)
            values = [v.reshape(-1, v.shape[-1])[used] for v in (one.vertices, one.normals, one.flow, one.course, one.joins, one.along)]
            yield corner, values[0] - [corner[0], 0.0, corner[1]], *values[1:], mine.reshape(-1, 3)

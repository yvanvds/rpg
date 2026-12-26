"""How a brook falls where its bed is steep (ribbons.py, #367; docs/design/world-building.md, "The steep
brooks"): from pool to pool, over ledges and between stones.

The points of a brook are 1.5 m apart, and its line stands up to 2 m above the bottom of the gully that the ground has
there. Here its water comes down to that bottom, and gets rows of vertices where it needs them: at each ledge, at the foot
of the fall below it, and in the pool after that. No ledge runs straight across, and no two are alike. The stones that
hold up the pools, and some more beside the water, are drawn by scripts/world/brook_stones.gd.
"""

import numpy as np
from scipy.interpolate import CubicSpline

import streams
from noise import smoothstep
from streams import DEPTH, LEVEL, STEP, WIDTH, X, Z

FINE = 0.25  # metres between the places where the ground along a brook is looked at
STEEP, OVER = (0.04, 0.13), 6.0  # tangents: from where a brook is a torrent, and where it wholly is; smoothed over so many metres
LOOKS_OVER = 9.0  # metres over which its look changes, more gradually than its shape
DEEP = (0.10, 0.04, 0.5)  # metres of water above the bottom: at least, more for each metre of width, and this part of its depth
LIES_ON = 0.06  # metres above the bottom, everywhere
LEAST = 0.12  # metres that it falls below a ledge, at least
# Tangent, over a metre or so: where it is less the water is one pool. And the same farther down a river (#372), whose steep stretches are
# less steep than a mountain's: half of one would have no ledge.
FALLS, FALLS_FARTHER_DOWN = 0.1, 0.06
LEDGE = (0.10, 0.07, 0.32)  # metres that a ledge holds up the water: at least, more for each metre of width, at most
LONG = (0.9, 0.25, 5.0)  # metres from ledge to ledge: at least, more for each metre of width, at most
UNLIKE = (0.6, 2.0)  # and so much shorter or longer than that
DROPS = (0.15, 0.25, 0.45)  # metres that a fall is long: at least, more for each metre that it is high, at most
CROOKED = (0.4, 0.3, 0.8)  # how far a ledge bends up and down the brook: of the pool, of its width, and in metres, at most
CROOKED_MOST = 2.1  # metres in a stretch farther down a river, which is wider (#372): with more it lies along the river, as a slab of dark glass
HANGS = 0.3  # and no farther than its gully falls so many metres, or its water would hang in the air
# In water wider than so many metres ledges from bank to bank look like stairs (#370). So there one bends so many metres more for each metre
# more, and goes down with its gully where it bends down the brook, wholly so where the water is ASKEW metres wide; it varies more in
# width, up to so much; pools are up to so many times longer; and fewer ledges are bare.
BROAD, ASKEW, BENDS_MORE, NARROWER, LONGER = 3.0, 4.0, 0.45, (0.08, 0.2), (0.4, 0.8)
CURVED = 1.4  # how much more the vertices of a ledge bend together, as each goes along with those beside it
APART = 0.03  # metres that two vertices are apart along the brook, at least
FROM_ENDS = (5.0, 6.0)  # metres from its spring, and from other water, without ledges
FOAM = (0.5, 0.1)  # of 1 at the foot of a fall, what is left some way into the pool, and at the next ledge
WHITE = 0.35  # metres that a fall is high from which on it is wholly white
# Its stones: half as wide as one is, in metres (half of them are larger, and how unlike they are), and the smallest and the largest;
# how many ledges have none but one at a side; metres along the brook for each of the others, and where those lie, in halves of its width.
SIZE, UNEQUAL, SIZES = 0.2, 0.5, (0.11, 0.62)
BARE = 0.3
LOOSE, ASIDE = 0.9, (0.45, 1.7)
SHAPES = 3  # meshes of brook_stones.gd
STONE = 16  # numbers of each, as a MultiMesh has them: 12 of its transform, the level of the water beside it, how light it is, its moss, and how much higher it is wet

# The steep upper part of a river (#370), which is a torrent too. Tangents: where it is no more than the first it is calm, and somewhere
# it is more than the second; metres of calm water that end it, and in which it has to begin; and how wide it is at most, in metres.
CALM, FALLS_FAST, ENDS_AFTER, WIDEST = 0.05, 0.1, 120.0, 10.0
# And a steep stretch farther down (#372): it is more than this tangent over so many metres of it, or it stays a river with some white in it.
FARTHER_DOWN = (0.08, 40.0)


def _smooth(values, metres):
    reach = min(int(3 * metres / FINE), len(values) - 1)
    if reach < 1:
        return values
    kernel = np.exp(-0.5 * (np.arange(-reach, reach + 1) * FINE / metres) ** 2)
    return np.convolve(np.pad(values, reach, mode="edge"), kernel / kernel.sum(), "valid")


def lying(middles, sizes, turn, lean):
    """The transforms of stones, twelve numbers each as a MultiMesh has them: half as large as [sizes] round their own axes, then turned, then leaning
    by so much east and south."""
    cos, sin, none = np.cos(turn), np.sin(turn), np.zeros(len(turn))
    turned = np.stack([np.stack([cos, none, sin], 1), np.stack([none, none + 1, none], 1), np.stack([-sin, none, cos], 1)], axis=1)
    up = np.stack([lean[:, 0], none + 1, lean[:, 1]], axis=1)
    up /= np.linalg.norm(up, axis=1)[:, None]
    east = np.cross(up, np.array([0.0, 0.0, 1.0]))
    east /= np.linalg.norm(east, axis=1)[:, None]
    leaning = np.stack([east, up, np.cross(east, up)], axis=2)
    basis = leaning @ turned * sizes[:, None]
    return np.concatenate([basis, middles[..., None]], axis=2).reshape(-1, 12)


def on_line(column, at):
    """The x or the z of places [at] metres along a line, from that [column] of its points: round its bends, and not from point to point."""
    return CubicSpline(np.arange(len(column)), column)(at / STEP)


def fall_of(level):
    """The tangent by which a river falls, from its [level] at each FINE metres, without what is only some metres long."""
    return _smooth(-np.gradient(level, FINE), OVER)


def stretches(level, width):
    """The steep parts of a river: [(the metres from its source where one begins, and where it ends)]; from its [level] and its [width]
    at each FINE metres. One that begins at 0 is steep from its source on."""
    fall = fall_of(level)
    fall[np.maximum.accumulate(width > WIDEST)] = 0.0
    steep = np.concatenate([[0], np.flatnonzero(fall > CALM)])
    found = []
    for part in np.split(steep, np.flatnonzero(np.diff(steep) > ENDS_AFTER / FINE) + 1):
        first, last = part[0], part[-1]
        if not (fall[first:last + 1] > FALLS_FAST).any():
            continue
        if first > 0:
            fast = first + np.flatnonzero(fall[first:last + 1] > FARTHER_DOWN[0])
            if len(fast) * FINE < FARTHER_DOWN[1]:
                continue
            # Only from the calm water next to that: what falls a bit before it or after it stays a river.
            calm = np.flatnonzero(fall <= CALM)
            first, last = calm[calm < fast[0]][-1] + 1, np.append(calm[calm > fast[-1]], len(fall))[0] - 1
        found.append((float(first * FINE), float(last * FINE)))
    return found


class Torrent:
    """A brook along [line], points of streams.py, on the ground of [heights](places, highest). It comes down to [end], the
    level of the water that it ends in. [line] is changed: its levels become those of its water without
    the ledges. A stretch [farther_down] a river goes over into other water in so many metres at either end: there it has no ledges."""

    def __init__(self, line, heights, end, farther_down=0.0):
        self.farther_down = farther_down
        self.heights, self.random = heights, np.random.default_rng([int(abs(v) * 100) for v in line[-1, :2]])
        at = self._at(line)
        level, width = self._along(line, at, LEVEL), self._along(line, at, WIDTH)
        self.is_steep = smoothstep((_smooth(-np.gradient(level, FINE), OVER) - STEEP[0]) / (STEEP[1] - STEEP[0]))
        self.any = bool((self.is_steep > 0.02).any())
        if not self.any:
            return
        bottom = heights(np.column_stack([on_line(line[:, i], at) for i in (X, Z)]), True)
        low = np.maximum(_smooth(bottom, 0.4), bottom) + DEEP[0] + DEEP[1] * width + DEEP[2] * self._along(line, at, DEPTH)
        level = np.maximum(level - self.is_steep * np.maximum(level - low, 0.0), np.where(self.is_steep > 0, bottom + LIES_ON, -np.inf))
        # What it can't run out of is a pool.
        level = np.maximum.accumulate(np.maximum(level, end)[::-1])[::-1]
        line[:, LEVEL] = np.minimum(np.interp(np.arange(len(line)) * STEP, at, level), np.maximum(line[:, LEVEL], end))
        # As low as its water can be anywhere: its bed does not come through it farther down either.
        self.level, self.lowest = level, np.maximum.accumulate(np.minimum(bottom + LIES_ON, level)[::-1])[::-1]

    @staticmethod
    def _at(line):
        return np.linspace(0.0, (len(line) - 1) * STEP, (len(line) - 1) * round(STEP / FINE) + 1)

    @staticmethod
    def _along(line, at, column):
        return np.interp(at, np.arange(len(line)) * STEP, line[:, column])

    def rows(self, line, own, across):
        """The rows of vertices of its ribbon, along [line], which is that of before with more points in the water that it ends in;
        [own] of them are its own: (the metres along it of each row; for each vertex [across] how many metres farther on it is, and
        how much narrower the row is; the level; how much of a torrent it is, for its shape and for its look; its foam)."""
        knots = np.arange(len(line)) * STEP
        if not self.any:
            none = np.zeros(len(line))
            return knots, np.zeros((len(line), across)), none + 1.0, line[:, LEVEL], none, none, none
        random, count = self.random, len(self.level)
        falls = np.maximum(_smooth(-np.gradient(self.level, FINE), 0.8), 0.0)
        looks = _smooth(self.is_steep, LOOKS_OVER)
        width = np.interp(np.arange(count) * FINE, knots, line[:, WIDTH])
        falls_from = FALLS_FARTHER_DOWN if self.farther_down else FALLS
        begins, last = FROM_ENDS[0] + self.farther_down, (own - 1) * STEP - FROM_ENDS[1] - self.farther_down
        rows = []  # (metres along, how crooked, how wide, level, foam)
        self.ledges = []  # (metres along, level, metres that its fall is long)
        at, level, knot, foam = 0.0, self.level[0], 0, 0.0
        straight = np.zeros(across)

        def value(values, metres):
            place = min(metres / FINE, count - 1.001)
            i = int(place)
            return float(values[i] + (values[i + 1] - values[i]) * (place - i))

        while knot < len(line):
            here = min(int(at / FINE), count - 1)
            is_pool = at < begins or at >= last or falls[here] < falls_from or self.is_steep[here] < 0.1
            if not is_pool:
                wide = width[here]
                holds = min(LEDGE[0] + LEDGE[1] * wide, LEDGE[2])
                length = np.clip((1.2 * holds + 0.1) / falls[here] * 1.2, LONG[0] + LONG[1] * wide, LONG[2]) * random.uniform(UNLIKE[0], UNLIKE[1] + min(LONGER[0] * max(wide - BROAD, 0.0), LONGER[1]))
                drop = level - value(self.level, at + length)
                is_pool = drop < LEAST or (self.farther_down > 0.0 and at + length > last)
            if is_pool:
                level = min(level, float(line[knot, LEVEL]))
                rows.append((knots[knot], straight, 1.0, level, 0.0))
                at, knot, foam = knots[knot] + 1e-3, knot + 1, 0.0
                continue
            falling = np.clip(DROPS[0] + DROPS[1] * drop, DROPS[0], DROPS[2])
            ledge = max(at + length - falling, at + 0.35)
            foot = ledge + falling
            more = max(wide - BROAD, 0.0)
            crooked = random.uniform(-1.0, 1.0, across)
            if across > 4:
                # In a curve: each by itself they are teeth, which one sees as glass from upstream.
                # With more vertices farther along, or they would be teeth again.
                for _ in range(across // 6):
                    crooked = np.clip(CURVED * np.convolve(np.pad(crooked, 1, mode="edge"), [0.25, 0.5, 0.25], "valid"), -1.0, 1.0)
            if more > 0.0:
                # Askew as a whole too, to either side.
                crooked = 0.6 * crooked + 0.7 * random.uniform(-1.0, 1.0) * np.linspace(-1.0, 1.0, across)
            crooked *= min(CROOKED[0] * (ledge - at), CROOKED[1] * wide, CROOKED[2] + BENDS_MORE * more, CROOKED_MOST if self.farther_down else np.inf, HANGS / (1.0 - 0.8 * self._askew(wide)) / falls[here])
            low = value(self.lowest, ledge)
            at_ledge = min(level - 0.01, max(min(level, value(self.level, ledge) + holds), low))
            slides = np.clip((level - at_ledge) / (ledge - at) / 0.6, 0.0, 1.0)
            # Its pool: to where the foam of the last fall has thinned out, and with the bends of the brook.
            first = at + max(0.35, CROOKED[2] * 0.6 + 0.1)
            inside = [first, *(k for k in knots[(knots > first + 0.4) & (knots < ledge - 0.6)])]
            for place in inside if ledge - first > 0.35 else []:
                share = (place - at) / (ledge - at)
                in_pool = min(level + (at_ledge - level) * share ** 1.5, value(self.level, place) + holds)
                in_pool = max(in_pool, at_ledge, min(value(self.lowest, place), level))
                level_before = rows[-1][3] if rows else level
                rows.append((place, straight, 1.0, min(in_pool, level_before), foam * FOAM[0] * max(1.0 - 1.2 * share, 0.0) + 0.55 * slides))
            at_ledge = min(at_ledge, rows[-1][3] if rows else at_ledge)
            narrow = random.uniform(0.75 - min(NARROWER[0] * more, NARROWER[1]), 1.0)
            rows.append((ledge, crooked, narrow, at_ledge, FOAM[1] + 0.55 * slides))
            at_foot = max(value(self.level, foot) - 0.3 * (value(self.level, foot) - value(self.lowest, foot)), value(self.lowest, foot))
            level = min(at_foot, at_ledge - 0.02)
            foam = 0.25 + 0.75 * float(smoothstep((at_ledge - level) / WHITE))
            rows.append((foot, crooked, (1.0 + narrow) / 2, level, foam))
            self.ledges.append((ledge, at_ledge, foot - ledge))
            at, knot = foot, int(np.searchsorted(knots, foot + 0.5))
        along, offsets, narrow, level, foam = (np.array(column) for column in zip(*rows))
        fine = np.arange(count) * FINE
        # However crooked two ledges are, no vertex comes before the one upstream of it.
        apart = APART * np.arange(len(along))[:, None]
        offsets = np.maximum.accumulate(along[:, None] + offsets - apart, axis=0) + apart - along[:, None]
        # Never up, and at its end as before.
        level = np.maximum(level, line[-1, LEVEL])
        return along, offsets, narrow, level, np.interp(along, fine, self.is_steep), np.interp(along, fine, looks), foam

    @staticmethod
    def _askew(width):
        return np.clip((width - BROAD) / (ASKEW - BROAD), 0.0, 1.0)

    def lower(self, along, at, width):
        """How many metres the water is lower than the level of its row at each vertex [at] metres along it, for rows at [along]."""
        if not self.any:
            return np.zeros(at.shape)
        fine = np.arange(len(self.level)) * FINE
        return (np.interp(along, fine, self.level)[:, None] - np.interp(at, fine, self.level)) * self._askew(width)[:, None]

    @staticmethod
    def _size(random):
        return float(np.clip(SIZE * np.exp(UNEQUAL * random.normal()), *SIZES))

    def stones(self, line, moss_at):
        """The stones in it and beside it, STONE numbers each. [line] is its own points; [moss_at] tells how mossy it is at places."""
        if not self.any:
            return np.zeros((0, STONE))
        random, long = self.random, (len(line) - 1) * STEP
        spline = CubicSpline(np.arange(len(line)), line[:, :2])
        found = []  # metres along and aside, the level that its top has, or NaN for one that lies on the ground, half its width, and the water beside it
        for ledge, level, drop in self.ledges:
            wide = float(np.interp(ledge / STEP, np.arange(len(line)), line[:, WIDTH]))
            count = 1 if random.uniform() < BARE * min(BROAD / wide, 1.0) ** 2 else random.integers(2, 4 + int(wide / 0.8))
            for i in range(count):
                aside = random.uniform(0.35, 0.62) * random.choice([-1.0, 1.0]) if count == 1 else random.uniform(-0.62, 0.62)
                size = self._size(random) * (0.8 + 0.12 * wide)
                # The small ones lie under the water, or just in it; the large ones stand out of it.
                top = level + 0.9 * (size - SIZE) + random.uniform(-0.12, 0.08)
                found.append((ledge + 0.4 * drop + random.uniform(-0.35, 0.3), aside * wide, top, size, level))
        steep = np.interp(np.arange(0.0, long, LOOSE), np.arange(len(self.is_steep)) * FINE, self.is_steep)
        for i in np.flatnonzero(random.uniform(0.0, 1.0, len(steep)) < steep):
            along = min((i + random.uniform(0.0, 1.0)) * LOOSE, long)
            if along < FROM_ENDS[0] or along > long - FROM_ENDS[1] / 2:
                continue
            wide = float(np.interp(along / STEP, np.arange(len(line)), line[:, WIDTH]))
            aside = random.choice([-1.0, 1.0]) * random.uniform(*ASIDE) * max(wide, 1.0) / 2
            size = 0.8 * self._size(random)
            found.append((along, aside, np.nan, size, float(np.interp(along, np.arange(len(self.level)) * FINE, self.level))))
        if not found:
            return np.zeros((0, STONE))
        along, aside, top, size, water = np.array(found).T
        way = spline(along / STEP, 1)
        way /= np.maximum(np.hypot(*way.T), 1e-9)[:, None]
        places = spline(along / STEP) + aside[:, None] * np.stack([-way[:, 1], way[:, 0]], axis=1)
        ground = self.heights(places, False)
        # Half its height: enough to come up out of the ground to its top.
        high = np.where(np.isnan(top), size * random.uniform(0.5, 0.85, len(size)), np.maximum(size * 0.6, 0.62 * (top - ground + 0.15)))
        size = np.maximum(size, 0.75 * high)
        middle = np.where(np.isnan(top), ground + 0.25 * high, top - 0.85 * high)
        # None hangs on the side of its gully.
        kept = np.where(np.isnan(top), ground - water < 0.5, top - ground > 0.05) & (size < SIZES[1] * 1.2)
        turn = random.uniform(0.0, 2 * np.pi, len(size))
        lean = random.normal(0.0, 0.18, (len(size), 2))
        # Round its own axes, then turned, then leaning a bit, and down the slope with the ground.
        sizes = np.stack([size * random.uniform(0.85, 1.35, len(size)), high, size * random.uniform(0.75, 1.1, len(size))], axis=1)
        transform = lying(np.stack([places[:, 0], middle, places[:, 1]], axis=1), sizes, turn, lean + 0.25 * way)
        light = random.uniform(0.0, 1.0, len(size))
        return np.column_stack([transform, water, light, moss_at(places), np.zeros(len(size))])[kept]

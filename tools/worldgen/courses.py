"""The courses of the rivers of the world map (terrain.py), out of the cells that
rivers.py traced: how much land drains into each, how wide and deep that makes it, and
how it winds (#290; docs/design/world-building.md, "The rivers").

- **The water**: each pixel of the land drains into a river, a lake or the sea. A river
  has what drains into it so far, and all of a river that joins it, from there on. One
  that leaves a lake starts with all that ran into the lake.
- **The size** follows from that: width_of() and depth_of() hold for any water that
  runs, however small. So a river never gets narrower on its way, but where an arm leaves it.
- **A river for ships** (#303) is wider than its land would make it, from the place where
  ships can sail it: as wide as the layout says, growing with the water that it gets.
- **An arm** takes its share of the water of the river it leaves, and that river goes on with
  the rest. Water here is width times depth, so the arms together carry what the river had.
- **The course** is the traced one without the steps of its pixels, and winding: in bends
  that are as long as the river is wide, and in longer ones that lead it through its
  valley. Both are small where it falls fast. It keeps to the ground near its level, to its
  valley, and off the lakes, the coast and the fixed points.

A river is a line of points STEP metres apart, from its source to its end: arrays of
COLUMNS. It needs nothing but numpy.
"""

import heapq

import numpy as np

import rivers
from noise import fractal, smoothstep

COLUMNS = ["x", "z", "level", "width", "depth"]
X, Z, LEVEL, WIDTH, DEPTH = range(5)
STEP = 4.0

# The size of a river, in metres, by the m2 that drain into it: SPRING wide where it
# begins, and WIDE by the root of the m2. That is wider than a real river of our small
# continent would be. Its depth goes by its width.
SPRING, WIDE = 2.4, 0.0059
DEEP, DEEPER = 0.15, 0.72
# A river gets as wide as ships need over so many metres for each metre of width that it gains.
SHIP_RUN = 14.0
SHIP_FALL = 0.0055  # tangent: the most that it falls there
GRADED = 100.0  # metres above the place where ships must stop from where on a river falls ever more gently
# And going up from there it may fall more: how much this tangent grows by a metre, and from about how
# many metres on that grows too, so that a source in the mountains, far up, stays where it is.
STEEPENS, STEEPER = 0.0002, 200.0
# Over how many times its width a river gets wider where another joins it, and narrower where an
# arm leaves it: no notch in its bank.
MEETS = 1.5
# Metres along the river over which the water from the land beside it arrives, so that
# the river does not widen all at once where there is no other river to see.
SEEP = 300.0
# On its way to the coast a river gets wider: (from so many times its width before the coast,
# and so many times as wide there). The first is its last stretch, the second its mouth.
MOUTH = ((5.0, 1.2), (2.4, 1.25))
# Under the sea its bed goes on until the sea is deeper, but at most so many metres, and gets wider by so
# much a metre: by the first over as many metres as it is wide, and by the second after that.
UNDER_SEA, FAN = 900.0, (0.4, 0.1)

SMOOTH = 45.0  # metres: how far the steps of the pixels are smoothed out
# Bends, in metres: (how long, and how far they lead at most to the side). The first are
# those of a river's valley. The second go by its width, within limits.
VALLEY_BENDS = (750.0, 75.0)
BENDS, BEND_LIMITS = (13.0, 0.22), (60.0, 1500.0)
# How uneven they are: the longest are so many times as long as the middle ones, and the
# smallest are this part as wide as the widest.
UNEVEN = (2.0, 0.15)
LEAST_ROOM = 480.0  # metres: a river has room for the bends of this length at least, however small it is
# Tangents: a river that falls less than the first winds freely, and one that falls more than
# the second only by the last number as much.
CALM = (0.012, 0.09, 0.4)
# The ground on which a river may wind, against its level: so much lower, and so much higher.
LOWER, HIGHER = 1.0, 8.0
CLEAR = 110.0  # metres from a fixed point that a river keeps
SHORE = 70.0  # and from a lake and the coast, but where it begins or ends there
# Where a river joins another it comes in at a slant, and an arm leaves so: over so many times the
# other's width and its own, by this many degrees, and so much farther along the other, as a part of that.
MEET_ROOM, INTO, SLANT = (0.9, 2.0), 28.0, 0.8
COME_DOWN = 150.0  # metres, or as many times the width of the other as the next number, over which a river comes down to the level of the sea or the river that it ends in
COME_DOWN_BESIDE = 1.8
ROOM = 1.2  # how many times its width a wide river keeps from both
SHARP = (0.3, 70.0)  # a bend is sharp when its radius is the width by this; over so many metres
# The radius of its sharpest bend: by its width, and in metres; and by the width of a large river, between
# which two widths it goes over into that.
TIGHTEST, TIGHTEST_LARGE = (1.7, 9.0), (0.95, 30.0, 90.0)
UNKINK = 14.0  # metres over which a large river is smoothed after that
WIDE_BEND = 30.0  # metres: a river so many times as wide has bends that are made wider in steps of so many points


def width_of(drained):
    """How wide water is that comes from [drained] m2 of land, in metres."""
    return np.sqrt(SPRING ** 2 + WIDE ** 2 * np.asarray(drained, float))


def depth_of(width):
    """How deep a river of this width is in its middle, in metres."""
    return DEEP * np.asarray(width, float) ** DEEPER


def width_with(width, share):
    """How wide a river of this [width] is with a [share] of its water: its depth goes by its
    width, so width times depth is that share of what it was."""
    return np.asarray(width, float) * np.asarray(share, float) ** (1.0 / (1.0 + DEEPER))


def _for_ships(river, width, drained, places, first):
    """[width] of a river, made wide enough for ships from its point [first] on."""
    least, most = river.feature["ship_width"]
    gained = np.clip((drained - drained[first]) / max(drained[-1] - drained[first], 1.0), 0.0, 1.0)
    more = max(least - width[first], 0.0)
    before = width + more * smoothstep(1.0 - (places[first] - places) / max(SHIP_RUN * more, STEP))
    return np.where(np.arange(len(places)) < first, before, np.maximum(width, np.sqrt(least ** 2 + (most ** 2 - least ** 2) * gained)))


# -- The water -------------------------------------------------------------------


def drainage(world, seeds):
    """How many m2 drain into each pixel that has water: the sea, the lakes, and [seeds],
    {pixel: level of its water}. Water runs from everywhere to the first of them that a
    rising flood would reach it from, so out of a hollow it runs over the lowest rim."""
    size, water, height = world.size, world.water.ravel().tolist(), world.height.ravel().tolist()
    goes_to, heap = [-1] * len(water), []
    for cell, kind in enumerate(water):
        if cell in seeds or kind:
            level = seeds[cell] if cell in seeds else world.sea_level if kind == rivers.SEA else world.lake_levels[kind]
            goes_to[cell] = cell
            heap.append((level, cell))
    heapq.heapify(heap)
    drained = [0] * len(water)
    while heap:
        level, cell = heapq.heappop(heap)
        end = goes_to[cell]
        drained[end] += 1
        row, column = divmod(cell, size)
        for r in range(max(row - 1, 0), min(row + 2, size)):
            for other in range(r * size + max(column - 1, 0), r * size + min(column + 2, size)):
                if goes_to[other] < 0:
                    goes_to[other] = end
                    heapq.heappush(heap, (max(level, height[other]), other))
    return np.array(drained) * world.pixel ** 2


class _Water:
    """What drains into each of [found], the traced rivers, along its cells."""

    def __init__(self, world, found):
        seeds = {}
        for river in found:
            for cell, level in zip(river.cells, river.levels):
                if world.water.flat[cell] == 0:
                    seeds[cell] = min(level, seeds.get(cell, level))
        drained = drainage(world, seeds)
        kinds = world.water.ravel()
        self.found = found
        self.into_lakes = {number: float(drained[kinds == number].sum()) for number in world.lake_levels}
        self.beside = {}
        for river in found:
            # The last cell of one that joins another is a cell of that one.
            own = np.array([drained[cell] if kinds[cell] == 0 else 0.0 for cell in river.cells])
            if river.joins:
                own[-1] = 0.0
            # And the first cell of an arm is one of the river it leaves.
            if river.arm_of:
                own[0] = 0.0
            self.beside[river] = np.cumsum(own)
        self._all, self._starts = {}, {}

    def start(self, river):
        """What a river begins with: what ran into the lake it leaves, or its share as an arm."""
        if river.arm_of:
            return river.feature["share"] * self._gathered(river.arm_of)
        if not river.leaves:
            return 0.0
        if river not in self._starts:
            into = self.into_lakes[river.leaves] + sum(self.end(r) for r in self.found if not r.joins and r.end == river.leaves)
            self._starts[river] = into / sum(r.leaves == river.leaves for r in self.found)
        return self._starts[river]

    def end(self, river):
        """All that a river has at its end."""
        return self._gathered(river) * (1.0 - sum(arm.feature["share"] for arm in self.found if arm.arm_of is river))

    def _gathered(self, river):
        """The same, with what its arms took."""
        if river not in self._all:
            self._all[river] = self.start(river) + float(self.beside[river][-1]) + sum(self.end(r) for r in self.found if r.joins is river)
        return self._all[river]

    def along(self, river, cells, places, joined):
        """What a river has at each of its points, [places] metres from its source and at
        [cells] of its traced course, when each of the rivers in [joined] joins it that many
        metres from its source, and before any arm leaves it."""

        beside = np.interp(cells, np.arange(len(self.beside[river])), self.beside[river])
        # The mean over the last SEEP metres; before the source there is nothing.
        total = np.concatenate([[0.0], np.cumsum((beside[1:] + beside[:-1]) / 2 * np.diff(places))])
        seeped = (total - np.interp(places - SEEP, places, total, left=0.0)) / SEEP
        own = self.start(river) + seeped
        return own + sum(self.end(other) * smoothstep((places - at) / (MEETS * width_of(np.interp(at, places, own) + self.end(other))))
                         for other, at in joined.items())

    def sizes(self, river, cells, places, joined, leaving, first_width):
        """(What a river has at each of its points, its width there, and the share that its arms
        left of both), the first two before any arm leaves it. The first three are as along() has
        them; each of the arms in [leaving] leaves it that many metres from its source, and
        [first_width] is how wide it begins when it is an arm itself."""
        drained = self.along(river, cells, places, joined)
        width = np.hypot(first_width, WIDE * np.sqrt(np.maximum(drained - drained[0], 0.0))) if river.arm_of else width_of(drained)
        if river.ships_at is not None:
            width = _for_ships(river, width, drained, places, _place(cells, river.ships_at))
        gone = (arm.feature["share"] * smoothstep((places - at) / (MEETS * np.interp(at, places, width))) for arm, at in leaving.items())
        return drained, width, 1.0 - sum(gone)


def _place(cells, cell):
    """Which of the points of a river, at [cells] of its traced course, is the first at [cell] or after it."""
    return min(int(np.searchsorted(cells, cell)), len(cells) - 1)


# -- The course ------------------------------------------------------------------


def _along(line):
    return np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(line[:, :2], axis=0).T))])


def _resampled(line):
    """[line] with its points STEP metres apart, or a little less."""
    along = _along(line)
    at = np.linspace(0.0, along[-1], int(np.ceil(along[-1] / STEP)) + 1)
    return np.stack([np.interp(at, along, column) for column in line.T], axis=1)


def _smoothed(values, metres):
    """[values], STEP metres apart, smoothed over that; its ends stay."""
    reach = min(int(3 * metres / STEP), len(values) - 1)
    if reach < 1:
        return values
    kernel = np.exp(-0.5 * (np.arange(-reach, reach + 1) * STEP / metres) ** 2)
    longer = np.concatenate([2 * values[0] - values[reach:0:-1], values, 2 * values[-1] - values[-2:-reach - 2:-1]])
    return np.convolve(longer, kernel / kernel.sum(), "valid")


def fall_of(line):
    """The slope of the water at each point, as a tangent."""
    return np.maximum(_smoothed(-np.gradient(line[:, LEVEL], STEP), 50.0), 0.0)


def bend_of(line):
    """How much a river bends at each point, for its width: 1 in a sharp bend to the right, looking
    along it, and -1 in one to the left. A bend counts a little farther on, where its bar lies."""
    way = np.diff(line[:, :2], axis=0)
    turn = np.unwrap(np.arctan2(way[:, 1], way[:, 0]))
    curve = np.gradient(np.interp(np.arange(len(line)) - 0.5, np.arange(len(turn)), turn), STEP)
    return np.clip(_smoothed(curve, SHARP[1]) * line[:, WIDTH] / SHARP[0], -1.0, 1.0)


def _sideways(line):
    way = np.gradient(line[:, :2], axis=0)
    way /= np.maximum(np.hypot(*way.T), 1e-9)[:, None]
    return np.stack([-way[:, 1], way[:, 0]], axis=1)


def sample(world, layer, x, z):
    """[layer] of the map at places, straight between its pixels."""
    at = [np.clip((v + world.layout["size"] / 2) / world.pixel - 0.5, 0, world.size - 1.001) for v in (z, x)]
    (row, down), (column, right) = ((v.astype(int), v - v.astype(int)) for v in at)
    top = layer[row, column] * (1 - right) + layer[row, column + 1] * right
    return top * (1 - down) + (layer[row + 1, column] * (1 - right) + layer[row + 1, column + 1] * right) * down


def _nearest(world, layer, x, z):
    at = (np.clip(((v + world.layout["size"] / 2) // world.pixel).astype(int), 0, world.size - 1) for v in (z, x))
    return layer[tuple(at)]


def _room(world, river, line, across, most, width):
    """How far the river, of this [width], may leave [line] along [across], in metres: up to [most]."""
    steps = np.arange(1, int(most.max() / 8.0) + 1) * 8.0
    room = np.full(len(line), most.max())
    x0, z0 = line[:, X], line[:, Z]
    valley = world.valleys.get(river.feature["id"])
    keep = np.maximum(ROOM * width, SHORE)
    shore = np.minimum(_nearest(world, world.shore, x0, z0), keep)
    lakes = [(inside, np.maximum(_nearest(world, inside, x0, z0), -keep)) for inside in world.lake_insides.values()]
    for step in steps[::-1]:
        x, z = x0 + step * across[:, 0], z0 + step * across[:, 1]
        above = sample(world, world.height, x, z) - line[:, LEVEL]
        free = (above > -LOWER) & (above < HIGHER) & (_nearest(world, world.shore, x, z) >= shore)
        for inside, here in lakes:
            free &= _nearest(world, inside, x, z) <= here
        if valley is not None:
            free &= _nearest(world, valley, x, z)
        for point in world.layout["fixed_points"]:
            away, before = (np.hypot(a - point["at"][0], b - point["at"][1]) for a, b in ((x, z), (x0, z0)))
            free &= away >= np.minimum(before, np.maximum(ROOM * width, CLEAR))
        room = np.where(free, room, step - 8.0)
    room = np.minimum(room, most)
    # Not wider than anywhere near.
    reach = int(24.0 / STEP)
    longer = np.pad(room, reach, mode="edge")
    room = np.min([longer[i:i + len(room)] for i in range(2 * reach + 1)], axis=0)
    return np.maximum(_smoothed(room, 24.0), 0.5)


def _bent(world, river, line, offsets, most, width):
    """[line] with each point moved sideways by its offset, as far as there is room, and at
    most by [most]. [width] is that of the river there."""
    side = _sideways(line)
    room = np.where(offsets > 0, _room(world, river, line, side, most, width), _room(world, river, line, -side, most, width))
    moved = line.copy()
    moved[:, :2] += (_smoothed(room * np.tanh(offsets / room), 8.0))[:, None] * side
    return _resampled(moved)


def _noise(world, river, name, at):
    """A curve of its own for each river, -1 to 1, that takes about 1 of [at] for a wave."""
    return np.clip(1.6 * fractal(at, np.full_like(at, 0.37), world.seed, f"{river.feature['id']}_{name}", 0.6, 1), -1.0, 1.0)


def _ends(line, metres):
    """0 at both ends of [line], and 1 from [metres] on."""
    along = np.arange(len(line)) * STEP
    return smoothstep(along / metres) * smoothstep((along[-1] - along) / metres)


def _wind(world, river, line, width, share):
    """[line] in bends, [share] of the size they have at most. [width] is by the traced
    cells, which the fourth value of each point counts."""
    def calm(line):
        return share * (1.0 - (1.0 - CALM[2]) * smoothstep((fall_of(line) - CALM[0]) / (CALM[1] - CALM[0])))

    def wide(line):
        return np.interp(line[:, 3], np.arange(len(width)), width)

    length, far = VALLEY_BENDS
    along = np.arange(len(line)) * STEP
    line = _bent(world, river, line, far * calm(line) * _noise(world, river, "valley", along / length) * _ends(line, length / 3),
                 np.full(len(line), far), wide(line))
    long = np.clip(BENDS[0] * wide(line), *BEND_LIMITS)
    # No two bends are alike, or a brook is a zigzag: one is up to four times as long as another,
    # some stretches hardly wind and others do so in wide loops, and small bends lie on large ones.
    waves = np.cumsum(STEP / long)
    waves = np.cumsum(STEP / long * UNEVEN[0] ** _noise(world, river, "length", waves / 2.3))
    size = UNEVEN[1] + (1.0 - UNEVEN[1]) * smoothstep(0.5 + 0.9 * _noise(world, river, "size", waves / 3.1))
    shape = 0.8 * np.sin(2 * np.pi * waves + 1.5 * _noise(world, river, "skew", waves / 1.3)) + 0.7 * _noise(world, river, "small", waves / 0.55)
    offsets = BENDS[1] * long * calm(line) * size * shape * _ends(line, 40.0)
    return _bent(world, river, line, offsets, BENDS[1] * np.maximum(long, LEAST_ROOM), wide(line))


def turns(line):
    """How much the river turns at each of its points but the ends, in radians."""
    way = np.diff(line[:, :2], axis=0)
    return np.abs(np.arctan2(way[:-1, 0] * way[1:, 1] - way[:-1, 1] * way[1:, 0], (way[:-1] * way[1:]).sum(axis=1)))


def _without_corners(line, width):
    """[line] with every bend at least as wide as TIGHTEST has it."""
    for _ in range(400):
        wide = width(line)[1:-1]
        by_width = np.interp(wide, TIGHTEST_LARGE[1:], (TIGHTEST[0], TIGHTEST_LARGE[0]))
        sharp = turns(line) * np.maximum(by_width * wide, TIGHTEST[1]) > STEP
        if not sharp.any():
            break
        # The bend of a wide river is so long that it has to give way as a whole.
        far = np.unique([1, max(int(wide[sharp].max() / WIDE_BEND), 1)])
        for apart in far[::-1]:
            soft = np.convolve(np.pad(sharp, 1), np.ones(4 * apart + 1), "same") > 0
            soft = np.convolve(soft, np.ones(apart) / apart, "same") if apart > 1 else soft.astype(float)
            soft[[0, -1]] = 0.0
            at = np.arange(len(line))
            reach = np.minimum(np.minimum(at, at[::-1]), apart)
            middle = (line[at - reach] + line[at + reach]) / 2
            line = line + (middle - line) * soft[:, None] / 2
        line = _resampled(line)
    # What is left of a corner in a large river is a kink of one point.
    large = smoothstep((width(line) - TIGHTEST_LARGE[1]) / (TIGHTEST_LARGE[2] - TIGHTEST_LARGE[1]))
    if large.any():
        for column in (0, 1):
            line[:, column] += large * (_smoothed(line[:, column], UNKINK) - line[:, column])
        line = _resampled(line)
    return line


def crossings(line):
    """The places where a line crosses itself, as (x, z)."""
    a, way = line[:-1, :2], np.diff(line[:, :2], axis=0)
    found = []
    for i in range(len(way) - 2):
        to, theirs = a[i + 2:] - a[i], way[i + 2:]
        cross = way[i, 0] * theirs[:, 1] - way[i, 1] * theirs[:, 0]
        with np.errstate(divide="ignore", invalid="ignore"):
            t = (to[:, 0] * theirs[:, 1] - to[:, 1] * theirs[:, 0]) / cross
            u = (to[:, 0] * way[i, 1] - to[:, 1] * way[i, 0]) / cross
        if ((t >= 0) & (t < 1) & (u >= 0) & (u < 1)).any():
            found.append(tuple(a[i]))
    return found


def _traced(river, world):
    """The points [x, z, level, cell] of a river as it was traced, STEP metres apart."""
    cells, levels = list(river.cells), list(river.levels)
    first = 0
    row, column = divmod(cells[0], world.size)
    # An outflow starts in its lake, not beside it.
    if river.leaves:
        beside = next((r * world.size + c for r in range(max(row - 1, 0), min(row + 2, world.size))
                       for c in range(max(column - 1, 0), min(column + 2, world.size)) if world.water[r, c] == river.leaves), None)
        if beside is not None:
            cells, levels, first = [beside, *cells], [levels[0], *levels], -1
    return np.array([[*world.place_of(cell), level, max(first + i, 0)] for i, (cell, level) in enumerate(zip(cells, levels))])


def _cut_to(main, width, line, end):
    """[line] from or to where it meets the river [main], which has this [width] at its points,
    and which point of that this is: at its last point, or its first when [end] is 0."""
    if end == 0:
        found, at = _cut_to(main, width, line[::-1], -1)
        return found[::-1], at
    # It ends as soon as it is in the water of the other river, which may be sooner than where it was going.
    away = np.hypot(line[:, X, None] - main[:, X], line[:, Z, None] - main[:, Z])
    inside = away.min(axis=1) < np.maximum(width[away.argmin(axis=1)] / 2, STEP)
    last = max(int(np.argmax(inside)), 2)
    at = int(np.argmin(np.hypot(*(main[:, :2] - line[last, :2]).T)))
    return _resampled(np.concatenate([line[:last], [[*main[at, :2], *line[last, 2:]]]])), at


def _slanting(main, line, at, room):
    """[line], a river that ends at the point [at] of the river [main], coming in at a slant and
    not square to it, over its last [room] metres: (that line, and the point where it ends now)."""
    back = min(int(room / STEP), len(line) // 2)
    if back < 2:
        return line, at
    first = len(line) - 1 - back
    start, way = line[first, :2], line[first, :2] - line[max(first - 2, 0), :2]
    way = way / max(np.hypot(*way), 1e-9)
    t = np.linspace(0.0, 1.0, 2 * back + 1)[:, None]
    side = np.sign(_side_of(main, line[first:first + 1])[0]) or 1.0
    for slant in (SLANT, 0.75 * SLANT, 0.5 * SLANT, 0.25 * SLANT):
        last = min(at + int(slant * back), len(main) - 3)
        if last <= at:
            break
        end, with_it = main[last, :2], main[last + 2, :2] - main[last - 2, :2]
        with_it = with_it / max(np.hypot(*with_it), 1e-9)
        in_ = -side * np.array([-with_it[1], with_it[0]])
        arrives = with_it * np.cos(np.radians(INTO)) + in_ * np.sin(np.radians(INTO))
        reach = 0.4 * np.hypot(*(end - start))
        curve = ((1 - t) ** 3 * start + 3 * (1 - t) ** 2 * t * (start + reach * way)
                 + 3 * (1 - t) * t ** 2 * (end - reach * arrives) + t ** 3 * end)
        # Never over to the other side and back.
        if (side * _side_of(main, curve[:-2]) > 0).all():
            rest = line[first, 2:] + (line[-1, 2:] - line[first, 2:]) * t
            return _resampled(np.concatenate([line[:first], np.column_stack([curve, rest])])), last
    return line, at


def _side_of(main, places):
    """How far each of [places] lies to the right of the river [main], in metres, below 0 to its left."""
    to = places[:, None, :2] - main[None, :, :2]
    nearest = np.hypot(to[..., 0], to[..., 1]).argmin(axis=1)
    way = np.gradient(main[:, :2], axis=0)[nearest]
    to = to[np.arange(len(places)), nearest]
    return (way[:, 0] * to[:, 1] - way[:, 1] * to[:, 0]) / np.maximum(np.hypot(*way.T), 1e-9)


def _lay(river, world, water, done):
    """(The points [x, z, level, cell] of a river, how far along the river it joins, or that it
    is an arm of, that is)."""
    line = _traced(river, world)
    main = done[river.joins] if river.joins else None
    trunk = done[river.arm_of] if river.arm_of else None
    if trunk is not None:
        line[0, :2] = trunk[np.argmin(np.abs(trunk[:, 3] - river.leaves_at)), :2]
    if main is not None:
        end = np.argmin(np.hypot(*(main[:, :2] - line[-1, :2]).T))
        if np.hypot(*(main[end, :2] - line[-1, :2])) > 1.0:
            line = np.concatenate([line, [[*main[end, :2], line[-1, LEVEL], line[-1, 3]]]])
    line = _resampled(line)
    line = _resampled(np.stack([_smoothed(line[:, 0], SMOOTH), _smoothed(line[:, 1], SMOOTH), line[:, 2], line[:, 3]], axis=1))
    # About how wide it will be, which its bends go by.
    cells = np.arange(len(river.cells), dtype=float)
    places = cells * world.pixel * 1.1
    joined = {other: places[other.join_at] for other in water.found if other.joins is river}
    leaving = {arm: places[arm.leaves_at] for arm in water.found if arm.arm_of is river}
    _, full, left = water.sizes(river, cells, places, joined, leaving,
                                river.arm_of and _arm_width(river, river.arm_of.about[river.leaves_at]))
    river.about = full
    width = width_with(full, left)

    def wide(line):
        return np.interp(line[:, 3], cells, width)

    for share in (1.0, 0.6, 0.3, 0.0):
        found, at = _without_corners(_wind(world, river, line, width, share), wide), 0.0
        for other, end in ((main, -1), (trunk, 0)):
            if other is not None:
                about = (river.joins or river.arm_of).about
                across = np.interp(other[:, 3], np.arange(len(about)), about)
                found, at = _cut_to(other, across, found, end)
                room = MEET_ROOM[0] * across[at] + MEET_ROOM[1] * wide(found)[end]
                if end == 0:  # An arm leaves as a river comes in, but the other way round.
                    turned, at = _slanting(other[::-1], found[::-1], len(other) - 1 - at, room)
                    found, at = turned[::-1], len(other) - 1 - at
                else:
                    found, at = _slanting(other, found, at, room)
                found, at = _without_corners(found, wide), at * STEP
        if not crossings(found):
            break
    return found, at


def _arm_width(arm, trunk_width):
    """How wide an arm begins, where the river it leaves is so wide before that."""
    return float(width_with(trunk_width, arm.feature["share"]))


def _graded(level):
    """[level] of the water, STEP metres apart, brought down so that it falls ever more gently
    on its way and nowhere faster than it has to: no rapids for ships."""
    corners = []

    def rise(a, b):
        return (level[b] - level[a]) / (b - a)

    for i in range(len(level)):
        while len(corners) > 1 and rise(corners[-2], corners[-1]) >= rise(corners[-1], i):
            corners.pop()
        corners.append(i)
    return np.minimum.accumulate(np.interp(np.arange(len(level)), corners, level[corners]))


def _level_out(world, found, lines, joins, widths, ships):
    """Brings the levels down to the ground on the new courses, and each river to that of
    what it ends in, so that none ever runs up. [joins] is the point of a river where another
    joins it, or leaves it as an arm; from the point [ships] on it falls gently."""
    def end_of(river):
        return world.sea_level if river.end == rivers.SEA else world.lake_levels[river.end]

    for river in found:
        line, end = lines[river], end_of(river)
        on_land = _nearest(world, world.water, line[:, X], line[:, Z]) == 0
        ground = np.where(on_land, sample(world, world.height, line[:, X], line[:, Z]), np.inf)
        level = np.maximum(np.minimum.accumulate(np.minimum(line[:, LEVEL], ground)), end)
        if river.end == rivers.SEA and not river.joins:
            # It is down at the sea before its banks end.
            line[:, LEVEL] = level
            _come_down(line, _last(on_land), end, _last(on_land) - widths[river][-1] / 2 / STEP)
        else:
            line[:, LEVEL] = level

    def lower(river, start, level):
        line = lines[river]
        line[start:, LEVEL] = np.minimum(line[start:, LEVEL], level)
        if river.joins:
            lower(river.joins, joins[river], line[-1, LEVEL])

    # Which points of a river lie in the water of the one that it joins or leaves, and beside which of its points.
    beside = {river: _in_water(lines[river], widths[river], lines[other], widths[other], joins[river], bool(river.arm_of))
              for river in found for other in [river.joins or river.arm_of] if other}
    for river in found:
        if river.joins:
            first, at = beside[river]
            for point, level in zip(at, lines[river][first:, LEVEL].copy()):
                lower(river.joins, point, level)
    for river, first in ships.items():
        first = max(first - int(GRADED / STEP), 0)  # What is left of a rapid ends before the ships do.
        level = lines[river][:, LEVEL]
        level[first:] = _graded(level[first:])
        # The most that it may have fallen by each point: so it goes over into what is steeper without a step.
        up = STEP * np.maximum(first - np.arange(len(level)), 0)
        fallen = np.cumsum(SHIP_FALL + STEEPENS * up * (1 + up / STEEPER)) * STEP
        level[:] = np.minimum.accumulate((level + fallen)[::-1])[::-1] - fallen
    for river in found:
        if river.arm_of:
            # It has the level of the river that it leaves, until it is out of the water of that.
            line, (last, at) = lines[river], beside[river]
            line[:last + 1, LEVEL] = lines[river.arm_of][at, LEVEL]
            down = np.maximum(line[last, LEVEL] - SHIP_FALL * STEP * np.arange(len(line) - last), end_of(river))
            line[last:, LEVEL] = np.maximum(_graded(np.minimum(line[last:, LEVEL], line[last, LEVEL])), down)
    for river in lines:  # A river that joins another comes after it.
        if river.joins:
            # In the water of the other river it is at the level of that, and it is down there before.
            line, (first, at) = lines[river], beside[river]
            line[first:, LEVEL] = lines[river.joins][at, LEVEL]
            _come_down(line, first, line[first, LEVEL], first, max(COME_DOWN, COME_DOWN_BESIDE * widths[river.joins][at[0]]))


def _in_water(line, own, main, width, at, leaves):
    """Of a river that joins the river [main] at its point [at], or [leaves] it there: (from
    which of its points on some of its water lies in that, or up to which; and for each of
    those points the one of [main] beside it). [own] and [width] are how wide the two are."""
    reach = int((2 * width[at] + own.max()) / STEP) + 8
    near = slice(max(at - reach, 0), at + reach + 1)
    away = np.hypot(line[:, X, None] - main[near, X], line[:, Z, None] - main[near, Z])
    beside = near.start + away.argmin(axis=1)
    inside = away.min(axis=1) < (width[beside] + own) / 2 + STEP
    if leaves:
        last = int(np.argmin(inside)) - 1 if not inside.all() else len(line) - 1
        return max(last, 0), np.maximum.accumulate(beside[:max(last, 0) + 1])
    first = len(line) - int(np.argmin(inside[::-1])) if not inside.all() else 0
    first = min(first, len(line) - 1)
    return first, np.minimum(np.maximum.accumulate(beside[first:]), at)


def _come_down(line, point, end, there, over=COME_DOWN):
    """Brings a river down to the level [end] over the last metres before its point [point], so
    that it is as low as that at the point [there]."""
    back = max(point - int(over / STEP), 0)
    slope = max(1.3 * (line[back, LEVEL] - end) / over, 0.01)
    line[back:, LEVEL] = np.minimum(line[back:, LEVEL], end + slope * np.maximum((there - np.arange(back, len(line))) * STEP, 0.0))


def _last(mask):
    """The place of the last True in [mask]."""
    return len(mask) - 1 - int(np.argmax(mask[::-1]))


def lay_all(world, found):
    """Gives each of the traced rivers [found] its course: its [line], an array of COLUMNS,
    [drained], the m2 that drain into it at each point, and [ships_from], the point of its
    line from where ships can sail it, or None."""
    water = _Water(world, found)
    for river in found:
        river.ships_at = None
        if "ships_from" in river.feature:
            place = np.array(world.place_of(world.bent_cell(river.feature["ships_from"])))
            river.ships_at = int(np.argmin([np.hypot(*(world.place_of(cell) - place)) for cell in river.cells]))
    lines, joins, left = {}, {}, list(found)
    while left:
        # A river that joins another comes after it, and so does an arm.
        river = next(r for r in left if (r.joins or r.arm_of or None) in (None, *lines))
        lines[river], at = _lay(river, world, water, lines)
        if river.joins or river.arm_of:
            joins[river] = int(round(at / STEP))
        left.remove(river)
    widths, depths, full, ships = {}, {}, {}, {}
    for river, line in lines.items():
        places = _along(line)
        joined = {other: places[joins[other]] for other in found if other.joins is river}
        leaving = {arm: places[joins[arm]] for arm in found if arm.arm_of is river}
        drained, full[river], left = water.sizes(river, line[:, 3], places, joined, leaving,
                                                 river.arm_of and _arm_width(river, full[river.arm_of][joins[river]]))
        river.drained, width = drained * left, width_with(full[river], left)
        if river.ships_at is not None:
            ships[river] = _place(line[:, 3], river.ships_at)
        if river.end == rivers.SEA and not river.joins:
            # Its mouth gets wider, and no deeper.
            line, width, river.drained, depths[river] = _opened(world, line, width, river.drained)
            lines[river] = line
        widths[river] = width
    _level_out(world, found, lines, joins, widths, ships)
    for river in found:
        river.ships_from = ships.get(river)
        river.line = np.column_stack([lines[river][:, :3], widths[river], depths.get(river, depth_of(widths[river]))])


def points_of(line):
    """A river's points as the files have them."""
    return [[round(float(v), digits) for v, digits in zip(point, (2, 2, 3, 2, 2))] for point in line]


def _opened(world, line, width, drained):
    """(The points of a river that ends in the sea, its width there, what drains into it, and
    its depth): it widens on its way to the coast, and its bed goes on under the sea, for its
    own width at least, until the sea is as deep."""
    way = line[-1, :2] - line[-4, :2]
    way *= STEP / np.hypot(*way)
    # It turns away from the coast.
    off, out = [_smoothed_shore(world, axis) for axis in (1, 0)], [line[-1, :2]]
    for _ in range(int(UNDER_SEA / STEP)):
        away = np.array([float(_nearest(world, layer, *out[-1][:, None])[0]) for layer in off])
        way = 0.97 * way + 0.03 * STEP * away / max(np.hypot(*away), 1e-9)
        way *= STEP / np.hypot(*way)
        out.append(out[-1] + way)
    out = np.array(out[1:])
    deep = sample(world, world.height, out[:, 0], out[:, 1]) < world.sea_level - depth_of(width[-1]) - 0.3
    more = max(int(np.argmax(deep)) if deep.any() else len(out), int(np.ceil(width[-1] / STEP)), 2)
    out = np.column_stack([out[:more], np.tile(line[-1, 2:], (more, 1))])
    line = np.concatenate([line, out])
    width, drained = (np.concatenate([v, np.full(more, v[-1])]) for v in (width, drained))
    coast = _last(_nearest(world, world.water, line[:, X], line[:, Z]) == 0)
    left = (coast - np.arange(len(line))) * STEP / width[-1]
    more = np.prod([1.0 + (times - 1.0) * smoothstep(1.0 - left / long) for long, times in MOUTH], axis=0)
    fan = FAN[0] * np.clip(-left, 0.0, 1.0) + FAN[1] * np.maximum(-left - 1.0, 0.0)
    return line, width * (more + fan), drained, depth_of(width)


def _smoothed_shore(world, axis):
    """How fast the coast gets farther away along an [axis] of the map, about each pixel of the sea."""
    out = -np.clip(world.shore, -4000.0, 4000.0)
    return (np.roll(out, -8, axis) - np.roll(out, 8, axis)) / 16.0

"""The courses of the rivers of the world map (terrain.py), out of the cells that
rivers.py traced: how much land drains into each, how wide and deep that makes it, and
how it winds (#290; docs/design/world-building.md, "The rivers").

- **The water**: each pixel of the land drains into a river, a lake or the sea. A river
  has what drains into it so far, and all of a river that joins it, from there on. One
  that leaves a lake starts with all that ran into the lake.
- **The size** follows from that alone: width_of() and depth_of() hold for any water that
  runs, however small. So a river never gets narrower on its way.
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
# Metres along the river over which the water from the land beside it arrives, so that
# the river does not widen all at once where there is no other river to see.
SEEP = 300.0
# On its way to the coast a river gets wider: (from so many times its width before the coast,
# and so many times as wide there). The first is its last stretch, the second its mouth.
MOUTH = ((5.0, 1.2), (2.4, 1.25))

SMOOTH = 45.0  # metres: how far the steps of the pixels are smoothed out
# Bends, in metres: (how long, and how far they lead at most to the side). The first are
# those of a river's valley. The second go by its width, within limits.
VALLEY_BENDS = (750.0, 75.0)
BENDS, BEND_LIMITS = (13.0, 0.17), (60.0, 480.0)
# Tangents: a river that falls less than the first winds freely, and one that falls more than
# the second only by the last number as much.
CALM = (0.012, 0.09, 0.4)
# The ground on which a river may wind, against its level: so much lower, and so much higher.
LOWER, HIGHER = 1.0, 8.0
CLEAR = 110.0  # metres from a fixed point that a river keeps
SHORE = 70.0  # and from a lake and the coast, but where it begins or ends there
TIGHTEST = (1.2, 9.0)  # the radius of its sharpest bend: by its width, and in metres


def width_of(drained):
    """How wide water is that comes from [drained] m2 of land, in metres."""
    return np.sqrt(SPRING ** 2 + WIDE ** 2 * np.asarray(drained, float))


def depth_of(width):
    """How deep a river of this width is in its middle, in metres."""
    return DEEP * np.asarray(width, float) ** DEEPER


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
            self.beside[river] = np.cumsum(own)
        self._all, self._starts = {}, {}

    def start(self, river):
        """What a river begins with: what ran into the lake it leaves."""
        if not river.leaves:
            return 0.0
        if river not in self._starts:
            into = self.into_lakes[river.leaves] + sum(self.end(r) for r in self.found if not r.joins and r.end == river.leaves)
            self._starts[river] = into / sum(r.leaves == river.leaves for r in self.found)
        return self._starts[river]

    def end(self, river):
        """All that a river has at its end."""
        if river not in self._all:
            self._all[river] = self.start(river) + float(self.beside[river][-1]) + sum(self.end(r) for r in self.found if r.joins is river)
        return self._all[river]

    def along(self, river, cells, places, joined):
        """What a river has at each of its points, [places] metres from its source and at
        [cells] of its traced course, when each of the rivers in [joined] joins it that many
        metres from its source."""
        beside = np.interp(cells, np.arange(len(self.beside[river])), self.beside[river])
        # The mean over the last SEEP metres; before the source there is nothing.
        total = np.concatenate([[0.0], np.cumsum((beside[1:] + beside[:-1]) / 2 * np.diff(places))])
        seeped = (total - np.interp(places - SEEP, places, total, left=0.0)) / SEEP
        return self.start(river) + seeped + sum(self.end(other) * (places >= at) for other, at in joined.items())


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


def _room(world, river, line, across, most):
    """How far the river may leave [line] along [across], in metres: up to [most]."""
    steps = np.arange(1, int(most / 8.0) + 1) * 8.0
    room = np.full(len(line), most)
    x0, z0 = line[:, X], line[:, Z]
    valley = world.valleys.get(river.feature["id"])
    shore = np.minimum(_nearest(world, world.shore, x0, z0), SHORE)
    lakes = [(inside, np.maximum(_nearest(world, inside, x0, z0), -SHORE)) for inside in world.lake_insides.values()]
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
            free &= away >= np.minimum(before, CLEAR)
        room = np.where(free, room, step - 8.0)
    # Not wider than anywhere near.
    reach = int(24.0 / STEP)
    longer = np.pad(room, reach, mode="edge")
    room = np.min([longer[i:i + len(room)] for i in range(2 * reach + 1)], axis=0)
    return np.maximum(_smoothed(room, 24.0), 0.5)


def _bent(world, river, line, offsets, most):
    """[line] with each point moved sideways by its offset, as far as there is room."""
    side = _sideways(line)
    room = np.where(offsets > 0, _room(world, river, line, side, most), _room(world, river, line, -side, most))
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

    length, far = VALLEY_BENDS
    along = np.arange(len(line)) * STEP
    line = _bent(world, river, line, far * calm(line) * _noise(world, river, "valley", along / length) * _ends(line, length / 3), far)
    long = np.clip(BENDS[0] * np.interp(line[:, 3], np.arange(len(width)), width), *BEND_LIMITS)
    # No two bends are alike: neither as long nor as wide.
    waves = np.cumsum(STEP / long)
    waves = np.cumsum(STEP / long * (1.0 + 0.45 * _noise(world, river, "length", waves / 1.7)))
    size = 0.7 + 0.3 * _noise(world, river, "size", waves / 1.3)
    offsets = BENDS[1] * long * calm(line) * size * np.sin(2 * np.pi * waves) * _ends(line, 40.0)
    return _bent(world, river, line, offsets, BENDS[1] * BEND_LIMITS[1])


def turns(line):
    """How much the river turns at each of its points but the ends, in radians."""
    way = np.diff(line[:, :2], axis=0)
    return np.abs(np.arctan2(way[:-1, 0] * way[1:, 1] - way[:-1, 1] * way[1:, 0], (way[:-1] * way[1:]).sum(axis=1)))


def _without_corners(line, width):
    """[line] with every bend at least as wide as TIGHTEST has it."""
    for _ in range(400):
        least = np.maximum(TIGHTEST[0] * width(line)[1:-1], TIGHTEST[1])
        sharp = turns(line) * least > STEP
        if not sharp.any():
            break
        soft = np.convolve(np.pad(sharp, 1), np.ones(5), "same") > 0
        soft[[0, -1]] = False
        middle = (np.roll(line, 1, axis=0) + np.roll(line, -1, axis=0)) / 2
        line = _resampled(np.where(soft[:, None], (line + middle) / 2, line))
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


def _lay(river, world, water, done):
    """(The points [x, z, level, cell] of a river, how far along the river it joins that is)."""
    line = _traced(river, world)
    main = done[river.joins] if river.joins else None
    if main is not None:
        end = np.argmin(np.hypot(*(main[:, :2] - line[-1, :2]).T))
        if np.hypot(*(main[end, :2] - line[-1, :2])) > 1.0:
            line = np.concatenate([line, [[*main[end, :2], line[-1, LEVEL], line[-1, 3]]]])
    line = _resampled(line)
    line = _resampled(np.stack([_smoothed(line[:, 0], SMOOTH), _smoothed(line[:, 1], SMOOTH), line[:, 2], line[:, 3]], axis=1))
    joined = {other: float(other.join_at) for other in water.found if other.joins is river}
    cells = np.arange(len(river.cells), dtype=float)
    drained = water.along(river, cells, cells * world.pixel * 1.1, {r: at * world.pixel * 1.1 for r, at in joined.items()})
    width = width_of(drained)

    def wide(line):
        return np.interp(line[:, 3], cells, width)

    for share in (1.0, 0.6, 0.3, 0.0):
        found, at = _without_corners(_wind(world, river, line, width, share), wide), 0.0
        if main is not None:
            # It may meet the other river sooner than where it was going.
            away = np.array([np.hypot(*(main[:, :2] - point[:2]).T).min() for point in found])
            last = max(int(np.argmax(away < STEP)), 2)
            end = np.argmin(np.hypot(*(main[:, :2] - found[last, :2]).T))
            found = np.concatenate([found[:last], [[*main[end, :2], *found[last, 2:]]]])
            found, at = _without_corners(_resampled(found), wide), end * STEP
        if not crossings(found):
            break
    return found, at


def _level_out(world, found, lines, joins, widths):
    """Brings the levels down to the ground on the new courses, and each river to that of
    what it ends in, so that none ever runs up."""
    for river in found:
        line = lines[river]
        end = world.sea_level if river.end == rivers.SEA else world.lake_levels[river.end]
        on_land = _nearest(world, world.water, line[:, X], line[:, Z]) == 0
        ground = np.where(on_land, sample(world, world.height, line[:, X], line[:, Z]), np.inf)
        level = np.maximum(np.minimum.accumulate(np.minimum(line[:, LEVEL], ground)), end)
        if river.end == rivers.SEA and not river.joins:
            # It is down at the sea before its banks end.
            left = (len(line) - 1 - np.arange(len(line))) * STEP - (len(line) - 1 - _last(on_land)) * STEP - widths[river][-1] / 2
            back = max(_last(on_land) - int(150.0 / STEP), 0)
            slope = max(1.3 * (level[back] - end) / 150.0, 0.01)
            level[back:] = np.minimum(level[back:], end + slope * np.maximum(left[back:], 0.0))
        line[:, LEVEL] = level

    def lower(river, start, level):
        line = lines[river]
        line[start:, LEVEL] = np.minimum(line[start:, LEVEL], level)
        if river.joins:
            lower(river.joins, joins[river], line[-1, LEVEL])

    for river in found:
        if river.joins:
            lower(river.joins, joins[river], lines[river][-1, LEVEL])
    for river in found:
        if river.joins:
            # In the water of the other river it is at the level of that.
            line, main, at = lines[river], lines[river.joins], joins[river]
            away = np.hypot(line[:, X] - main[at, X], line[:, Z] - main[at, Z])
            inside = away < widths[river.joins][at] / 2 + STEP
            first = len(line) - int(np.argmin(inside[::-1])) if not inside.all() else 0
            line[first:, LEVEL] = main[at, LEVEL]


def _last(mask):
    """The place of the last True in [mask]."""
    return len(mask) - 1 - int(np.argmax(mask[::-1]))


def lay_all(world, found):
    """Gives each of the traced rivers [found] its course: its [line], an array of COLUMNS,
    and [drained], the m2 that drain into it at each point."""
    water = _Water(world, found)
    lines, joins, left = {}, {}, list(found)
    while left:
        # A river that joins another comes after it.
        river = next(r for r in left if not r.joins or r.joins in lines)
        lines[river], at = _lay(river, world, water, lines)
        if river.joins:
            joins[river] = int(round(at / STEP))
        left.remove(river)
    widths = {}
    for river, line in lines.items():
        places = _along(line)
        joined = {other: places[joins[other]] for other in found if other.joins is river}
        river.drained = water.along(river, line[:, 3], places, joined)
        width = width_of(river.drained)
        if river.end == rivers.SEA and not river.joins:
            line, width, river.drained = _opened(world, line, width, river.drained)
            lines[river] = line
        widths[river] = width
    _level_out(world, found, lines, joins, widths)
    for river in found:
        width = widths[river]
        river.line = np.column_stack([lines[river][:, :3], width, depth_of(width)])


def points_of(line):
    """A river's points as the files have them."""
    return [[round(float(v), digits) for v, digits in zip(point, (2, 2, 3, 2, 2))] for point in line]


def _opened(world, line, width, drained):
    """The end of a river in the sea: it widens on its way to the coast, and goes on under
    the sea for about its own width."""
    more = max(int(np.ceil(width[-1] / STEP)), 2)
    way = line[-1, :2] - line[-4, :2]
    way *= STEP / np.hypot(*way)
    out = np.column_stack([line[-1, :2] + way * np.arange(1, more + 1)[:, None], np.tile(line[-1, 2:], (more, 1))])
    line = np.concatenate([line, out])
    width, drained = (np.concatenate([v, np.full(more, v[-1])]) for v in (width, drained))
    coast = _last(_nearest(world, world.water, line[:, X], line[:, Z]) == 0)
    left = (coast - np.arange(len(line))) * STEP / width[-1]
    more = np.prod([1.0 + (times - 1.0) * smoothstep(1.0 - left / long) for long, times in MOUTH], axis=0)
    return line, width * (more + 0.4 * np.maximum(-left, 0.0)), drained

"""The water of the brooks (build_water.py, #291; docs/design/world-building.md, "The brooks"): a
ribbon along the line of each, as wide as the brook is, whatever the grid of the ground.

It is level across, and its two edges go down into the ground, so it ends in its bed and
never in the open. A vertex has what one of the other water has: see build_water.py. The ribbon
is cut up by the same squares, so that only the brooks near the camera are drawn.

Where it ends in other water that has a surface of its own (#362), both lie there, and the ribbon
goes over into the other: over the first metres inside the edge of that its level and its current become
those of the other, and water.gdshader lets it fade away by one more number of each vertex, "gone": up to 0
it is all there, and from 1 on nothing of it is left. In a river or a lake it goes on for some metres to do that. Those
have another colour, deeper and bluer: "river" says how much of that it has got already, all of it before it begins to go.

Where a brook is steep it falls over ledges and between stones (#367): torrents.py says where its rows of vertices are there.
"""

import numpy as np
from scipy.interpolate import CubicSpline

import courses
import noise
import streams
import torrents
from streams import LEVEL, STEP, WIDTH, X, Z

INNER, OUTER = 0.62, 1.32  # its four vertices across, in halves of its width
# And of one that is steep somewhere and at least so many metres wide, so that a ledge does not run straight across it.
WIDE, MORE = 1.6, 0.21
WIDER, STILL_MORE = 3.6, (0.13, 0.38)  # the same with eight
WIDEST, MOST = 7.5, (0.07, 0.21, 0.35, 0.49)  # and with twelve, for the steep stretches of rivers (#372)
UNEVEN = (0.3, 4.5)  # how much wider and narrower it gets, each side by itself, in waves of so many metres
IN_BED = 0.05  # metres that its edges lie under the ground, at least
OVER = (0.02, 0.12)  # metres that it stands above the ground at its inner vertices: at least, and at most above its level
UNDER_OTHER = 0.01  # metres that it is lower in the water that it ends in, where nothing of it is left
JOINS = (1.6, 0.8)  # metres over which it goes over into that, at most, and so many more for each metre that it is wide
IN_RIVER = 0.38  # which part of the half of the width of a river it never reaches
# In a brook: from its inner vertices on, as parts of the way from those to the outer ones. Farther out its water goes down
# into its bed, and from the other bank one looks over that at the stream behind it, which has to be all there.
IN_BROOK = (0.05, -0.65)
# Its current turns to that of the other, by at most so many m/s for each of those metres, or its ripples would be drawn out.
TURNS = 0.6
SPREADS = 0.12  # how much wider it gets there with each point that it goes on for
BESIDE = 0.5  # metres inside the edge of a river or a lake from where its own sides fade away too, as they no longer end in a bed
OPEN = 0.005  # metres above the ground: an edge as high as that ends in the open
NEAR = 12.0  # metres from its end within which the line of the other water is looked at
FROM = 9  # points of the stream that tell from which side it comes
ALL_THERE = -4.0  # how far it is gone where it is not
SEA = 0.03  # metres above the sea: as low as that a brook has become the sea
SMOOTH = 3.0  # metres over which its slope and its speed are smoothed

# Where a river falls as a brook does (#370): metres over which its own surface comes up under the ribbon, and over which that
# then fades away over it; and those before all that over which the ribbon gets a river's colour. Where it was calm before that (#372),
# the same the other way round.
COMES, GOES, COLOURS = 14.0, 12.0, 40.0
OUT_OF_LAKE = (3.0, 9.0)  # metres over which a brook comes up out of a small lake, and over which it then loses the colour of that
ROUND = 0.3  # how wide its ribbon is where it begins, of the width of the river


def read(folder, facts):
    """The streams of water.json with their points of streams.npy: [(id, what it flows into, points)]."""
    points = np.load(folder + "/streams.npy").astype(np.float64)
    found = []
    for stream in facts["streams"]:
        first, count = int(stream["first"]), int(stream["count"])
        found.append((stream["id"], stream["flows_into"], points[first:first + count]))
    if len(points) != sum(len(line) for *_, line in found):
        raise ValueError("its streams.npy is not that of its water.json")
    return found


class Other:
    """The water that a stream ends in, by a line of points: (x, z, level, the way that it runs east and south in m/s; and on its
    left and on its right how many metres from the line it begins and where it is all there). Without a [line] it is a lake,
    whose shore is where the stream ends. In what is [wide], so not in a brook, the stream has no bed for its own sides."""

    begins = False  # whether the stream comes out of it too

    def __init__(self, stream, line=None, wide=True):
        end, way = stream[-1, :2], stream[-1, :2] - stream[-3, :2]
        self.end, self.way, self.level = end, way / max(np.hypot(*way), 1e-9), stream[-1, LEVEL]
        self.width = stream[-1, WIDTH]
        self.over = JOINS[0] + JOINS[1] * self.width
        self.wide, self.line, self.right = wide, None, True
        if line is None:
            return
        near = np.flatnonzero(np.hypot(*(line[:, :2] - end).T) < NEAR + line[:, 5])
        self.line = line[max(near[0] - 1, 0):near[-1] + 2]
        # The side that it comes from: that of its last metres together, for it may end just across the line.
        away, values = self._beside(stream[-FROM:, :2])
        self.right = away.sum() >= 0
        begins, whole = values[-1, 5:] if self.right else values[-1, 3:5]
        self.over = max(min(self.over, begins - whole), 0.1)

    def _beside(self, places):
        """How far [places] are to the right of its line, and the rest of its points there."""
        first, step = self.line[:-1, :2], np.diff(self.line[:, :2], axis=0)
        long = np.maximum((step ** 2).sum(axis=1), 1e-9)
        off = places[:, None] - first
        share = np.clip((off * step).sum(axis=2) / long, 0.0, 1.0)
        off -= share[..., None] * step
        away = np.hypot(off[..., 0], off[..., 1])
        each, best = np.arange(len(places)), away.argmin(axis=1)
        share = share[each, best][:, None]
        side = np.sign(step[best, 0] * off[each, best, 1] - step[best, 1] * off[each, best, 0])
        return side * away[each, best], self.line[best, 2:] * (1 - share) + self.line[best + 1, 2:] * share

    def at(self, places):
        """(how many metres [places] lie past its nearer edge, how far the stream is gone there, the level of this, the way it
        runs, and how many metres they lie outside it, on either side)."""
        if self.line is None:
            inside = (places - self.end) @ self.way
            return inside, inside / self.over, np.full(len(places), self.level), np.zeros((len(places), 2)), -inside
        away, values = self._beside(places)
        begins, whole = values[:, 5:].T if self.right else values[:, 3:5].T
        inside = begins - (away if self.right else -away)
        gone = inside / np.clip(begins - whole, 0.1, JOINS[0] + JOINS[1] * self.width)
        return inside, gone, values[:, 0], values[:, 1:3], np.abs(away) - begins

    def colour(self, gone, left):
        """How much the stream has of a river's colour, by how far it is [gone] and the metres that are [left] of it."""
        return np.clip(1.0 + gone, 0.0, 1.0) if self.wide else np.zeros(gone.shape)

    def goes_on(self, stream, is_wet):
        """The points of [stream] with those that it needs to go over into this: ever more the way that this runs."""
        points, way = [stream], self.way
        while len(points) < 12:
            last = points[-1][-1]
            _, gone, _, flow, _ = (values[0] for values in self.at(last[None, :2]))
            if gone >= 1.0:
                break
            way = way + 0.35 * flow / max(np.hypot(*flow), 0.3)
            way = way / max(np.hypot(*way), 1e-9)
            point = last.copy()
            point[:2] += way * STEP
            point[LEVEL] = min(self.at(point[None, :2])[2][0], last[LEVEL])
            point[WIDTH] *= 1.0 + SPREADS
            if not is_wet(point):
                break
            points.append(point[None])
        return np.concatenate(points)


class Itself(Other):
    """The same river where it goes on calmly, for the ribbon of a steep part of it (#370), which ends in the middle of it: so that
    goes over into it along its way, and not from its side. With [begins] it was calm before that part too, and the ribbon
    comes out of it in the same way (#372)."""

    def __init__(self, line, flow, begins):
        self.line, self.over, self.wide, self.begins = river_line(line, flow), GOES, False, begins

    def goes_on(self, stream, is_wet):
        return stream

    def at(self, places):
        _, values = self._beside(places)
        none = np.zeros(len(places))
        return none, none + ALL_THERE, values[:, 0], values[:, 1:3], none

    def colour(self, gone, left):
        return noise.smoothstep(1.0 - (left - COMES - GOES) / COLOURS)


def river_line(line, flow):
    """The [line] of a river as Other takes it, from its points (x, z, level, width)."""
    begins = line[:, WIDTH] / 2
    whole = begins * IN_RIVER
    return np.column_stack([line[:, :3], flow, begins, whole, begins, whole])


def part_of(line, flow, first, until):
    """A river from [first] to [until] metres from its source as a stream, from its points (x, z, level, width, depth) and its [flow]:
    (points STEP metres apart, and the water that it ends in, and begins in if that is not its source)."""
    at = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(line[:, :2], axis=0).T))])
    along = first + np.arange(round((until - first) / STEP) + 1) * STEP
    points = np.column_stack([CubicSpline(at, line[:, :2])(along), *(np.interp(along, at, line[:, i]) for i in range(2, 5))])
    flow = np.column_stack([np.interp(along, at, flow[:, i]) for i in (0, 1)])
    if first > 0.0:
        return points, Itself(points.copy(), flow, True)
    last = Itself(points[-round(2 * (COMES + GOES) / STEP):].copy(), flow[-round(2 * (COMES + GOES) / STEP):], False)
    # It comes up round.
    from_end = 1.0 - np.minimum(along / np.maximum(points[:, WIDTH], 1e-6), 1.0)
    points[:, WIDTH] *= np.maximum(np.sqrt(1.0 - from_end ** 2), ROUND)
    return points, last


def _ways(line):
    """(the way that a stream runs, and its fall) at each of its points, STEP metres apart."""
    way = np.gradient(line[:, :2], axis=0)
    way /= np.maximum(np.hypot(*way.T), 1e-9)[:, None]
    return way, np.maximum(streams._smooth(-np.gradient(line[:, LEVEL], STEP), SMOOTH), 0.0)


class Ribbon:
    """The ribbon of one stream: [vertices] (four or six for each row: x, y, z), [normals], [flow] and [course] as those of
    build_water.make_mesh(), how far it is gone into the water that it ends in, how much it has of a river's colour, how much
    of a torrent it is and its foam ([joins]), how many metres along it and aside it is, in halves of its width ([along]),
    which of its edges end in the [open], and its [line] as Other takes it. [other] is the water that it ends in,
    if that is not the sea; [begins_in_river] if it comes out of that too, and [from_lake] if it begins in a small lake, of which it comes up. Its [torrent] knows its stones, along its [own] points."""

    def __init__(self, ground, grid, water, stream, speed_of, far, other=None, from_lake=False):
        self.name, into, line = stream

        def heights(ground, places):
            rows, columns = ((places[..., i].ravel() - v) / grid.pixel for i, v in ((1, grid.z0), (0, grid.x0)))
            return streams.heights_at(ground, rows, columns, True).reshape(places.shape[:-1])

        joined = water(line)
        line = line.copy()
        end = line[-1, LEVEL] if other is None or other.wide else min(line[-1, LEVEL], other.at(line[-1:, :2])[2][0])
        self.own, self.begins_in_river = line, other is not None and other.begins
        self.torrent = torrents.Torrent(line, lambda places, highest: heights(ground, places) if highest else -heights(-ground, places), end,
                                        COMES + GOES if self.begins_in_river else 0.0)
        if other is not None:
            line = other.goes_on(line, lambda point: heights(ground, point[None, :2])[0] < point[LEVEL] - OPEN)
        in_other = np.append(np.flatnonzero(joined), len(joined))[0] * STEP
        acrosses = np.array([-OUTER, -INNER, INNER, OUTER])
        if self.torrent.any and line[:, WIDTH].max() >= WIDE:
            widest = line[:, WIDTH].max()
            inner = [MORE] if widest < WIDER else STILL_MORE if widest < WIDEST or not self.begins_in_river else MOST
            acrosses = np.array([*(-v for v in (OUTER, INNER, *inner[::-1])), *inner, INNER, OUTER])
        along, on, narrow, levels, steep, looks, foam = self.torrent.rows(line, len(self.own), len(acrosses))
        joined = along >= in_other
        straight = np.stack([torrents.on_line(line[:, i], along) for i in (0, 1)], axis=-1)
        ground_there = heights(ground, straight)
        if self.torrent.any:
            # A top of the ground between two of the places that the torrent looked at.
            levels = np.maximum.accumulate(np.where((steep > 0) & ~joined, np.maximum(levels, ground_there + OVER[0]), levels)[::-1])[::-1]
        count, long = len(along), (len(line) - 1) * STEP
        way, fall = _ways(line)
        points = np.arange(len(line)) * STEP
        # Each vertex by itself, as a ledge is crooked: its place on the line, and the way there.
        at = np.clip(along[:, None] + on, 0.0, long)
        on_line = np.stack([torrents.on_line(line[:, i], at) for i in (0, 1)], axis=-1)
        ways = np.stack([np.interp(at, points, way[:, i]) for i in (0, 1)], axis=-1)
        ways /= np.maximum(np.hypot(ways[..., 0], ways[..., 1]), 1e-9)[..., None]
        way, fall, width, depth = ways[:, len(acrosses) // 2], np.interp(along, points, fall), *(np.interp(along, points, line[:, i]) for i in (WIDTH, courses.DEPTH))
        across = np.stack([-ways[..., 1], ways[..., 0]], axis=-1)
        own = line[-1, X] * 0.713 + line[-1, Z] * 0.371
        sides = [1.0 + UNEVEN[0] * np.clip(1.5 * noise.fractal(along / UNEVEN[1], np.full(count, own + side), 1, "ribbon", 1.0, 2), -1.0, 1.0) for side in (0.0, 7.3)]
        half = width / 2
        off = np.where(acrosses < 0, sides[0][:, None], sides[1][:, None]) * acrosses * (half * narrow)[:, None]
        places = on_line + off[..., None] * across
        highest, lowest = heights(ground, places), -heights(-ground, places)
        # Where a ledge of wide water bends down the brook it is lower, and never does the water rise.
        level = np.minimum.accumulate(levels[:, None] - self.torrent.lower(along, at, width), axis=0)
        level = np.maximum(level, levels[-1])
        # In a torrent its banks and its stones come through it.
        inner = np.clip(highest[:, 1:-1] + OVER[0], level[:, 1:-1], level[:, 1:-1] + OVER[1] * (1.0 - steep[:, None]))
        level[:, 1:-1] = inner
        speed = speed_of(fall, depth)
        pace = np.where(np.abs(acrosses) == OUTER, 0.6, 1.0)
        self.flow = ways * speed[:, None, None] * pace[None, :, None]
        self.gone = np.full(level.shape, ALL_THERE)
        # The metres to its nearest end that lies in other water.
        left_of_it = np.minimum(long - along, along) if other is not None and other.begins else long - along
        if other is not None:
            inside, gone, its_level, its_flow, outside = other.at(places.reshape(-1, 2))
            inside = inside.reshape(level.shape)
            gone = np.maximum(gone.reshape(level.shape), 1.0 - left_of_it[:, None] / other.over)
            if other.wide:
                gone[:, [0, -1]] += np.clip(inside[:, [0, -1]] / BESIDE, 0.0, 1.0)
            # Not where it comes near that water, or crosses its line, before its end.
            before = np.flatnonzero((outside.reshape(level.shape)[:, 1:-1].min(axis=1) > 1.0) | (long - along > 2 * NEAR))
            start = min(before[-1] + 1, count - 2) if len(before) and not other.begins else 0
            self.gone[start:] = np.maximum(gone[start:], ALL_THERE)
            share = np.clip(self.gone, 0.0, 1.0)
            level += share * (its_level.reshape(level.shape) - UNDER_OTHER - level)
            # But its bed doesn't come through it.
            level[:, 1:-1] = np.maximum(level[:, 1:-1], np.minimum(highest[:, 1:-1] + OVER[0], inner))
            turn = its_flow.reshape(*level.shape, 2) - self.flow
            most = TURNS * other.over / np.maximum(np.hypot(turn[..., 0], turn[..., 1]), 1e-6)
            self.flow += (share * np.minimum(most, 1.0))[..., None] * turn
        river = np.zeros(level.shape) if other is None else other.colour(self.gone, np.repeat(left_of_it[:, None], len(acrosses), axis=1))
        if from_lake:
            begun = np.repeat(1.0 - along[:, None] / OUT_OF_LAKE[0], len(acrosses), axis=1)
            self.gone = np.maximum(self.gone, np.maximum(begun, ALL_THERE))
            level -= np.clip(begun, 0.0, 1.0) * UNDER_OTHER
            river = np.maximum(river, np.clip(1.0 - (along[:, None] - OUT_OF_LAKE[0]) / OUT_OF_LAKE[1], 0.0, 1.0))
        # And for the brooks that end in this one: its own level goes down to its bed from its inner vertices to the outer ones.
        ends = [np.abs(off[:, inner] + share * (off[:, outer] - off[:, inner])) for inner, outer in ((1, 0), (-2, -1)) for share in IN_BROOK]
        self.line = np.column_stack([on_line[:, len(acrosses) // 2], levels, self.flow[:, 1], *ends])
        self.joins = np.stack([self.gone, river, *(np.repeat(v[:, None], len(acrosses), axis=1) for v in (looks, foam))], axis=-1)
        self.along = np.stack([at, 2 * off / width[:, None]], axis=-1)
        # Its sides go down into the bed, but not where nothing of them is left.
        seen = self.gone[:, [0, -1]] < 1.0
        level[:, [0, -1]] = np.where(seen, np.minimum(level[:, [0, -1]], lowest[:, [0, -1]] - IN_BED), level[:, [0, -1]])
        middle = on_line[:, len(acrosses) // 2]
        self.open = middle[(seen & (level[:, [0, -1]] > highest[:, [0, -1]] + OPEN)).any(axis=1)]
        # Where the ground in its middle comes through it.
        self.dry = straight[(ground_there >= levels) & ~joined]
        # The metres to where it is as low as the sea.
        left = np.maximum(along[np.argmax(levels <= levels[-1] + SEA)] - along, 0.0) if into == "sea" else np.full(count, far)
        self.vertices = np.stack([places[..., 0], level, places[..., 1]], axis=-1)
        fall = fall + steep * (np.maximum(-np.gradient(levels, along), 0.0) - fall)
        normal = np.stack([fall * way[:, 0], np.ones(count), fall * way[:, 1]], axis=1)
        self.normals = np.repeat((normal / np.linalg.norm(normal, axis=1)[:, None])[:, None], len(acrosses), axis=1)
        self.course = np.stack([np.repeat(left[:, None], len(acrosses), axis=1), np.repeat(width[:, None], len(acrosses), axis=1), level - (highest + lowest) / 2], axis=-1)

    def pieces(self, side, half):
        """Its parts by the square of [side] metres that they lie in: {(x, z): (its first vertex, and the last)}, more
        than one for a square that it comes back to."""
        middle = (self.vertices[:-1, 1] + self.vertices[1:, -2]) / 2
        square = np.floor((middle[:, [0, 2]] + half) / side).astype(int)
        starts = np.concatenate([[0], np.flatnonzero((np.diff(square, axis=0) != 0).any(axis=1)) + 1, [len(square)]])
        for first, last in zip(starts, starts[1:]):
            yield tuple(square[first]), first, last


def make(ribbons, side, size):
    """A mesh of all the [ribbons] in each square of [side] metres: [(its north-west corner, vertices from that corner,
    normals, flow, course, joins, along, triangles)], row by row. A brook comes after the one that it ends in, and so is drawn over
    it, if [ribbons] are in that order."""
    squares = {}
    for ribbon in ribbons:
        for square, first, last in ribbon.pieces(side, size / 2):
            squares.setdefault(square[::-1], []).append((ribbon, first, last))
    for (row, column), parts in sorted(squares.items(), key=lambda item: item[0]):
        corner = [column * side - size / 2, row * side - size / 2]
        found, triangles, count = [[], [], [], [], [], []], [], 0
        for ribbon, first, last in parts:
            for into, values in zip(found, (ribbon.vertices - [corner[0], 0.0, corner[1]], ribbon.normals, ribbon.flow, ribbon.course, ribbon.joins, ribbon.along)):
                into.append(values[first:last + 1].reshape(-1, values.shape[-1]))
            wide = ribbon.vertices.shape[1]
            a = count + (np.arange(last - first)[:, None] * wide + np.arange(wide - 1)).ravel()
            # Clockwise from above, as the other water. The right side of a stream comes last across.
            triangles.append(np.stack([a, a + wide, a + wide + 1, a, a + wide + 1, a + 1], axis=1).reshape(-1, 3))
            count += wide * (last - first + 1)
        yield corner, *(np.concatenate(values) for values in found), np.concatenate(triangles)


def stones(found, cell):
    """The stones of a list of arrays, as a file for scripts/world/brook_stones.gd: (for each square of [cell] metres
    with any: its column and its row, its first stone, and how many it has of each shape; the numbers of all stones, by that)."""
    found = np.concatenate([np.zeros((0, torrents.STONE)), *found])
    square = np.floor(found[:, [3, 11]] / cell).astype(np.int64)
    shape = np.arange(len(found)) % torrents.SHAPES
    order = np.lexsort([shape, square[:, 0], square[:, 1]])
    found, square, shape = found[order], square[order], shape[order]
    squares, first, which = np.unique(square[:, ::-1], axis=0, return_index=True, return_inverse=True)
    counts = np.zeros((len(squares), torrents.SHAPES), np.int64)
    np.add.at(counts, (which.ravel(), shape), 1)
    # From the corner of their square.
    found[:, 3] -= square[:, 0] * cell
    found[:, 11] -= square[:, 1] * cell
    return np.column_stack([squares[:, ::-1], first, counts]), found

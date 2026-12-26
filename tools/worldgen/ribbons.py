"""The water of the brooks (build_water.py, #291; docs/design/world-building.md, "The brooks"): a
ribbon along the line of each, as wide as the brook is, whatever the grid of the ground.

It is level across, and its two edges go down into the ground, so it ends in its bed and
never in the open. A vertex has what one of the other water has: see build_water.py. The ribbon
is cut up by the same squares, so that only the brooks near the camera are drawn.
"""

import numpy as np

import courses
import noise
import streams
from streams import LEVEL, STEP, WIDTH, X, Z

INNER, OUTER = 0.62, 1.32  # its four vertices across, in halves of its width
UNEVEN = (0.3, 4.5)  # how much wider and narrower it gets, each side by itself, in waves of so many metres
IN_BED = 0.05  # metres that its edges lie under the ground, at least
OVER = (0.02, 0.12)  # metres that it stands above the ground at its inner vertices: at least, and at most above its level
UNDER_OTHER = 0.03  # metres that it is lower in the water that it ends in, which covers it
OPEN = 0.005  # metres above the ground: an edge as high as that ends in the open
SEA = 0.03  # metres above the sea: as low as that a brook has become the sea
SMOOTH = 3.0  # metres over which its slope and its speed are smoothed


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


class Ribbon:
    """The ribbon of one stream: [vertices] (four for each point: x, y, z), [normals], [flow] and [course] as those of
    build_water.make_mesh(), and which of its edges end in the [open]."""

    def __init__(self, ground, grid, water, stream, speed_of, far):
        name, into, line = stream
        count = len(line)
        way = np.gradient(line[:, :2], axis=0)
        way /= np.maximum(np.hypot(*way.T), 1e-9)[:, None]
        across = np.stack([-way[:, 1], way[:, 0]], axis=1)
        along = np.arange(count) * STEP
        own = line[-1, X] * 0.713 + line[-1, Z] * 0.371
        sides = [1.0 + UNEVEN[0] * np.clip(1.5 * noise.fractal(along / UNEVEN[1], np.full(count, own + side), 1, "ribbon", 1.0, 2), -1.0, 1.0) for side in (0.0, 7.3)]
        half = line[:, WIDTH] / 2
        off = np.stack([-OUTER * sides[0], -INNER * sides[0], INNER * sides[1], OUTER * sides[1]], axis=1) * half[:, None]
        places = line[:, None, :2] + off[..., None] * across[:, None]

        def heights(ground, places):
            rows, columns = ((places[..., i].ravel() - v) / grid.pixel for i, v in ((1, grid.z0), (0, grid.x0)))
            return streams.heights_at(ground, rows, columns, True).reshape(places.shape[:-1])

        highest, lowest = heights(ground, places), -heights(-ground, places)
        level = np.repeat(line[:, LEVEL, None], 4, axis=1)
        inner = np.clip(highest[:, 1:3] + OVER[0], level[:, 1:3], level[:, 1:3] + OVER[1])
        level[:, 1:3] = inner
        # In what it ends in there is water beside it, and no ground.
        joined = water(line)
        level[joined] -= UNDER_OTHER
        level[:, [0, 3]] = np.minimum(level[:, [0, 3]], lowest[:, [0, 3]] - IN_BED)
        self.open = line[(level[:, [0, 3]] > highest[:, [0, 3]] + OPEN).any(axis=1)][:, :2]
        # Where the ground in its middle comes through it.
        middle = heights(ground, line[:, None, :2])[:, 0]
        self.dry = line[(middle >= line[:, LEVEL]) & ~joined][:, :2]
        fall = np.maximum(streams._smooth(-np.gradient(line[:, LEVEL], STEP), SMOOTH), 0.0)
        speed = speed_of(fall, line[:, courses.DEPTH])
        # The metres to where it is as low as the sea.
        left = np.maximum(along[np.argmax(line[:, LEVEL] <= line[-1, LEVEL] + SEA)] - along, 0.0) if into == "sea" else np.full(count, far)
        pace = np.array([0.6, 1.0, 1.0, 0.6])
        self.vertices = np.stack([places[..., 0], level, places[..., 1]], axis=-1)
        normal = np.stack([fall * way[:, 0], np.ones(count), fall * way[:, 1]], axis=1)
        self.normals = np.repeat((normal / np.linalg.norm(normal, axis=1)[:, None])[:, None], 4, axis=1)
        self.flow = way[:, None] * speed[:, None, None] * pace[None, :, None]
        self.course = np.stack([np.repeat(left[:, None], 4, axis=1), np.repeat(line[:, WIDTH, None], 4, axis=1), level - (highest + lowest) / 2], axis=-1)

    def pieces(self, side, half):
        """Its parts by the square of [side] metres that they lie in: {(x, z): (its first vertex, and the last)}, more
        than one for a square that it comes back to."""
        middle = (self.vertices[:-1, 1] + self.vertices[1:, 2]) / 2
        square = np.floor((middle[:, [0, 2]] + half) / side).astype(int)
        starts = np.concatenate([[0], np.flatnonzero((np.diff(square, axis=0) != 0).any(axis=1)) + 1, [len(square)]])
        for first, last in zip(starts, starts[1:]):
            yield tuple(square[first]), first, last


def make(ribbons, side, size):
    """A mesh of all the [ribbons] in each square of [side] metres: [(its north-west corner, vertices from that corner,
    normals, flow, course, triangles)], row by row."""
    squares = {}
    for ribbon in ribbons:
        for square, first, last in ribbon.pieces(side, size / 2):
            squares.setdefault(square[::-1], []).append((ribbon, first, last))
    for (row, column), parts in sorted(squares.items(), key=lambda item: item[0]):
        corner = [column * side - size / 2, row * side - size / 2]
        found, triangles, count = [[], [], [], []], [], 0
        for ribbon, first, last in parts:
            for into, values in zip(found, (ribbon.vertices - [corner[0], 0.0, corner[1]], ribbon.normals, ribbon.flow, ribbon.course)):
                into.append(values[first:last + 1].reshape(-1, values.shape[-1]))
            a = count + (np.arange(last - first)[:, None] * 4 + np.arange(3)).ravel()
            # Clockwise from above, as the other water. The right side of a stream comes last across.
            triangles.append(np.stack([a, a + 4, a + 5, a, a + 5, a + 1], axis=1).reshape(-1, 3))
            count += 4 * (last - first + 1)
        yield corner, *(np.concatenate(values) for values in found), np.concatenate(triangles)

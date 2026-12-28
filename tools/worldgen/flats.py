"""Presses level places into the finished ground (#441; docs/design/world-building.md, "The passes and the summits"): climbs.py has it
make the floors of the passes and the fields in the snow, after the roads, when nothing runs over the ground any more.

A **flat** is a dict:

- **line**: points [x, z, height, metres from its middle to its side]; one point makes a round one. Along it the ground is nearly level.
- **up**, **down**: the tangents of the wall above it and of the slope below it, down to what was there. Both get steeper with each metre, so they always end.
- **rolls**: how many metres its floor goes up and down; **dish**: how many metres it is higher at its sides than in its middle; **ragged**: how uneven its sides
  and its walls are, 0 to 1.
- **hollows**: bowls in it, in which water can lie: [x, z, metres from its middle to its edge, metres deep], each as uneven.

What the ground does outside depends on nothing but the flat, so a flat changes nothing farther than FADES from its sides. By the water, on a road and in a
settlement nothing changes: Flats.kept().
"""

import numpy as np
from scipy import ndimage

import grids
import noise
import roads
from noise import smoothstep
from roads import WIDTH, X, Z

MUST, MAY = {"id", "line", "up", "down", "rolls", "ragged"}, {"dish", "hollows", "about"}
EVERY = 8.0  # metres: a window begins and ends at whole times that, for the ways are sought on a grid of so many
KEEP_ROAD = (1.6, 3.0)  # metres beside a road that stay as they are, and over which that ends
KEEP_TOWN = (4.0, 16.0)  # the same round a settlement
BLEND = 9.0  # metres over which the parts of a flat go over into each other
FOOT, BROW = 5.0, 9.0  # metres over which the wall above a flat begins to go up, and the slope below it to go down
STEEPENS = 0.012  # how much steeper both get with each metre
FADES = (70.0, 130.0)  # metres beyond a flat over which what it does ends anyway
DETAIL = 0.7  # how much of its own unevenness the ground keeps in a flat


def problems(flat):
    """What is wrong with a [flat], a line for each."""
    if not MUST <= set(flat) <= MUST | MAY:
        yield f"it must have {', '.join(sorted(MUST))}; look at {', '.join(sorted(set(flat) ^ MUST))}"
        return
    for what, name in (("line", "height"), ("hollows", "depth")):
        points = flat.get(what, [])
        if what == "line" and not points or any(len(point) != 4 for point in points) or any(point[3 if what == "line" else 2] <= 0 for point in points):
            yield f"\"{what}\" is a list of points with x, z, a {name} and how wide it is there"


class Flats:
    """The [ground], the heights of the whole world at [grid], in which one presses flats. It stays as it is by the [water], lines of (x, z,
    metres to either side; and how much more), by the [network] of roads, and in the settlements of the [world] that lie above the ground."""

    def __init__(self, world, water, network, grid, ground):
        self.world, self.grid, self.ground = world, grid, ground
        self.lines = [(line, more, roads.KEEP_OVER) for line, more in water]
        self.lines += [(np.column_stack([road.line[:, :2], road.line[:, WIDTH] / 2]), *KEEP_ROAD) for road in network]
        self.settlements = [place for place in world.layout.get("settlements", []) if not place.get("underground")]

    def window(self, least, most):
        """The square of the ground round the places from [least] to [most]: (its rows and columns, its Grid)."""
        pixel, count, every = self.grid.pixel, self.grid.count, round(EVERY / self.grid.pixel)
        first = np.floor((np.asarray(least) - [self.grid.x0, self.grid.z0]) / pixel).astype(int) // every * every
        side = int(np.ceil((np.asarray(most) - np.asarray(least)).max() / pixel)) + every
        side = min((side // every + 1) * every + 1, count)
        c0, r0 = np.clip(first, 0, count - side)
        return np.s_[r0:r0 + side, c0:c0 + side], grids.Grid(self.grid.x0 + c0 * pixel, self.grid.z0 + r0 * pixel, pixel, side)

    def kept(self, grid):
        """How much of the ground at [grid] may change, 0 to 1."""
        keep, far = np.ones(grid.shape, np.float32), grid.count * grid.pixel + 60.0
        for line, more, over in self.lines:
            here = (np.abs(line[:, 0] - grid.x0 - far / 2) < far / 2 + 60.0) & (np.abs(line[:, 1] - grid.z0 - far / 2) < far / 2 + 60.0)
            if here.any():
                roads._keep_off(keep, np.ascontiguousarray(line[here], np.float64), more, over, grid.x0, grid.z0, grid.pixel)
        at = np.stack(grid.places(), axis=-1)
        for place in self.settlements:
            for i in range(4):
                keep[roads.is_in(place, at, KEEP_TOWN[0] + KEEP_TOWN[1] * (3 - i) / 4)] *= i / 4
        return keep

    def press(self, flat):
        """Presses a [flat] into the ground."""
        line = np.array(flat["line"], float)
        reach = line[:, 3].max() * 1.8 + FADES[1]
        part, grid = self.window(line[:, :2].min(axis=0) - reach, line[:, :2].max(axis=0) + reach)
        ground = self.ground[part].astype(np.float64)
        self.ground[part] = (ground + self.kept(grid) * (shaped(flat, ground, grid, self.world.seed) - ground)).astype(self.ground.dtype)


def shaped(flat, ground, grid, seed):
    """[ground] at [grid] with a [flat] in it."""
    x, z = grid.places()
    line = np.array(flat["line"], float)
    if len(line) == 1:
        line = np.concatenate([line, line + [0.5, 0.0, 0.0, 0.0]])
    weights, height, wide, near = 0.0, 0.0, 0.0, np.full(grid.shape, np.inf)
    for a, b in zip(line, line[1:]):
        way = (b - a)[:2]
        t = np.clip(((x - a[0]) * way[0] + (z - a[1]) * way[1]) / (way @ way), 0.0, 1.0)
        away = np.hypot(x - a[0] - t * way[0], z - a[1] - t * way[1])
        weight = 1.0 / (away + BLEND) ** 4
        weights, height, wide = weights + weight, height + weight * (a[2] + t * (b[2] - a[2])), wide + weight * (a[3] + t * (b[3] - a[3]))
        near = np.minimum(near, away)
    height, wide = height / weights, wide / weights

    def rough(channel, wavelength, octaves):
        return noise.fractal(x, z, seed, f"flat_{flat['id']}_{channel}", wavelength, octaves)

    size = max(float(line[:, 3].max()), 8.0)
    wide = wide * np.exp(flat["ragged"] * 1.6 * rough("edge", 2.2 * size, 3))
    beyond = np.maximum(near - wide, 0.0)
    detail = np.clip(ground - ndimage.gaussian_filter(ground, 5.0, mode="nearest"), -1.2, 1.2)
    floor = height + flat.get("dish", 0.0) * np.minimum(near / wide, 1.5) ** 2 + flat["rolls"] * rough("rolls", 46.0, 3) + DETAIL * detail
    for i, (hx, hz, across, deep) in enumerate(flat.get("hollows", [])):
        away = np.hypot(x - hx, z - hz) / (across * np.exp(flat["ragged"] * 1.6 * rough(f"hollow_{i}", 2.2 * across, 2)))
        floor -= deep * smoothstep(1.35 * (1.0 - away))
    # The wall above it is of ribs and gullies.
    ribs = np.exp(flat["ragged"] * (1.1 * rough("ribs", 34.0, 3) + 0.8 * rough("crags", 11.0, 2)))
    more = 0.5 * STEEPENS * beyond * beyond
    high = floor + flat["up"] * ribs * beyond * beyond / (beyond + FOOT) + more + 1.4 * detail * smoothstep(beyond / 12.0)
    low = floor - flat["down"] * np.sqrt(ribs) * beyond * beyond / (beyond + BROW) - more
    new = np.where(ground > high, high, np.where(ground < low, low, ground))
    return new + smoothstep((beyond - FADES[0]) / (FADES[1] - FADES[0])) * (ground - new)

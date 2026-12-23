"""What the three ways to add detail to the coarse map share (detail.py, #246):
the coarse world itself, areas of the world at any resolution, the fine noise,
and how water runs over a height map.

Heights are square arrays, row 0 in the north, as in terrain.py.
"""

import heapq
import os
import sys

import numpy as np
from numba import njit
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.realpath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.dirname(HERE))

import layout as layouts  # noqa: E402
import noise  # noqa: E402
import terrain  # noqa: E402

COARSE = 16.0  # metres a pixel of the coarse map
SIZE = 16384.0  # metres: the side of the world
WHOLE_PIXEL = 8.0  # metres a pixel at which whole-world results are compared
CROP_SIZE = 2048.0
# The two crops, by their north-west corners, on whole pixels of the coarse map.
CROPS = {
    "mountains": (-1632.0, -5728.0),  # a peak of the Frostspine, and the head of the Moss
    "lowlands": (-1920.0, -1328.0),  # Mossbrook in the middle, the Moss, the edge of the Elder Hills
}
RIVER_HALF_WIDTH = 7.0
RIVER_DEPTH = 1.5


def coarse_world(spec=None):
    return terrain.World(layouts.load(spec or os.path.join(REPO, "data", "world", "layout.json")), COARSE)


class Area:
    """A square part of the world: its north-west corner, side and pixel, in metres."""

    def __init__(self, x0, z0, side, pixel):
        self.x0, self.z0, self.side, self.pixel = x0, z0, side, pixel
        self.count = round(side / pixel)

    def axes(self):
        middle = (np.arange(self.count) + 0.5) * self.pixel
        return self.x0 + middle, self.z0 + middle

    def grid(self):
        return np.meshgrid(*self.axes())

    def grown(self, margin):
        return Area(self.x0 - margin, self.z0 - margin, self.side + 2 * margin, self.pixel)

    def at(self, pixel):
        return Area(self.x0, self.z0, self.side, pixel)


def whole(pixel):
    return Area(-SIZE / 2, -SIZE / 2, SIZE, pixel)


def crop(name, pixel):
    return Area(*CROPS[name], CROP_SIZE, pixel)


def sample(layer, source, area, order=3):
    """[layer], which covers the area [source], at the pixels of [area]; past
    its edge it goes on level."""
    x, z = area.axes()
    rows, columns = (z - source.z0) / source.pixel - 0.5, (x - source.x0) / source.pixel - 0.5
    # Only the part that is needed, with room for the spline to settle.
    room = 24
    r0, c0 = max(int(rows[0]) - room, 0), max(int(columns[0]) - room, 0)
    part = layer[r0:int(rows[-1]) + room + 2, c0:int(columns[-1]) + room + 2]
    at = np.meshgrid(rows - r0, columns - c0, indexing="ij")
    return ndimage.map_coordinates(part.astype(np.float64), at, order=order, mode="nearest").astype(np.float32)


def block_mean(layer, times):
    if times == 1:
        return layer
    n = layer.shape[0] // times
    return layer.reshape(n, times, n, times).mean(axis=(1, 3))


def fine_noise(world, area, longest):
    """Fractal noise in metres, from wavelength [longest] down to two pixels.
    It is rougher where the coarse ground is steep, and half as strong at half
    the wavelength, which goes on from the noise in the coarse map itself."""
    slope = np.hypot(*np.gradient(world.height, COARSE))
    slope = ndimage.gaussian_filter(np.where(world.land, slope, 0.0), 6.0)
    strength = np.clip(0.012 + 0.16 * slope, 0.0, 0.1)  # metres high for each metre long
    x, z = area.grid()
    total, wavelength = np.zeros_like(x), longest
    while wavelength >= 2 * area.pixel:
        # A channel for each wavelength, so that every resolution has the same hills.
        total += wavelength * noise.fractal(x, z, world.seed, f"fine_{wavelength:g}", wavelength, 1)
        wavelength /= 2
    return (total * sample(strength, whole(COARSE), area, 1)).astype(np.float32)


# -- The rivers of the coarse map ---------------------------------------------


def river_lines(world):
    """For each river its points [x, z, water level], every 8 m or so, without
    the steps of the pixels it was traced on."""
    lines = {}
    for river in world.rivers:
        points = np.array([[*world.place_of(cell), level] for cell, level in zip(river.cells, river.levels)])
        points = np.repeat(points, 2, axis=0)
        ends = points[[0, -1]].copy()
        points[:, :2] = ndimage.gaussian_filter1d(points[:, :2], 5.0, axis=0, mode="nearest")
        points[[0, -1]] = ends
        lines[river.feature["id"]] = points
    return lines


def river_field(world, area, reach, falls=False):
    """(metres to the nearest river, the water level there), infinity farther
    than [reach] from one. Where rivers meet, the nearest counts. With [falls]
    the second is how steeply the river falls there, over about 100 m."""
    distance = np.full((area.count, area.count), np.inf, np.float32)
    level = np.zeros_like(distance)
    for points in river_lines(world).values():
        if falls:
            along = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(points[:, :2], axis=0).T))]) + np.arange(len(points)) * 1e-3
            points[:, 2] = ndimage.gaussian_filter1d(-np.gradient(points[:, 2], along), 6.0)
        _draw_line(distance, level, points, area.x0, area.z0, area.pixel, reach)
    return distance, level


@njit(cache=True)
def _draw_line(distance, level, points, x0, z0, pixel, reach):
    n = distance.shape[0]
    for i in range(len(points) - 1):
        ax, az, ah = points[i]
        bx, bz, bh = points[i + 1]
        c0 = max(int((min(ax, bx) - reach - x0) / pixel), 0)
        c1 = min(int((max(ax, bx) + reach - x0) / pixel) + 1, n)
        r0 = max(int((min(az, bz) - reach - z0) / pixel), 0)
        r1 = min(int((max(az, bz) + reach - z0) / pixel) + 1, n)
        dx, dz = bx - ax, bz - az
        length = dx * dx + dz * dz
        for r in range(r0, r1):
            z = z0 + (r + 0.5) * pixel
            for c in range(c0, c1):
                x = x0 + (c + 0.5) * pixel
                t = 0.0 if length == 0 else min(max(((x - ax) * dx + (z - az) * dz) / length, 0.0), 1.0)
                d = np.hypot(x - ax - t * dx, z - az - t * dz)
                if d <= reach and d < distance[r, c]:
                    distance[r, c] = d
                    level[r, c] = ah + t * (bh - ah)


# -- How water runs -------------------------------------------------------------


@njit(cache=True)
def flood(height, ends, carve):
    """Gives every pixel a way down to one of the pixels in the mask [ends] or
    the edge of the map (Barnes's priority flood). Returns (the ground without
    hollows, the pixels in the order the water reached them). A hollow is
    filled up to its rim, or with [carve] drained through a cut in its rim,
    and then filled only where it lies lower than the place it drains to."""
    n, m = height.shape
    step = np.float32(1e-3)
    ground = height.copy()
    parent = np.full(n * m, -1, np.int64)
    floor = np.empty(n * m, np.float32)  # what a pixel can be cut down to, and still drain
    done = np.zeros(n * m, np.bool_)
    order = np.empty(n * m, np.int64)
    heap = [(np.float32(0), np.int64(0))]
    heap.pop()
    for r in range(n):
        for c in range(m):
            if ends[r, c] or r == 0 or c == 0 or r == n - 1 or c == m - 1:
                heap.append((ground[r, c], np.int64(r * m + c)))
                floor[r * m + c] = ground[r, c]
                done[r * m + c] = True
    heapq.heapify(heap)
    count = 0
    while heap:
        level, cell = heapq.heappop(heap)
        order[count] = cell
        count += 1
        r, c = cell // m, cell % m
        for dr in range(-1, 2):
            for dc in range(-1, 2):
                rr, cc = r + dr, c + dc
                if rr < 0 or cc < 0 or rr >= n or cc >= m:
                    continue
                other = rr * m + cc
                if done[other]:
                    continue
                done[other] = True
                parent[other] = cell
                floor[other] = floor[cell] + step
                if ground[rr, cc] < level + step:
                    if carve:
                        # Cut back along the way the water came.
                        ground[rr, cc] = max(ground[rr, cc], floor[other])
                        low, back = ground[rr, cc] - step, cell
                        while parent[back] >= 0 and ground[back // m, back % m] > low:
                            ground[back // m, back % m] = low
                            low -= step
                            back = parent[back]
                    else:
                        ground[rr, cc] = level + step
                heapq.heappush(heap, (max(ground[rr, cc], level), np.int64(other)))
    return ground, order


@njit(cache=True)
def run_water(ground, ends):
    """Over [ground] without hollows: (the pixel each one drains to, -1 at an
    end, and how many pixels drain through each)."""
    n, m = ground.shape
    down = np.full(n * m, -1, np.int64)
    area = np.ones(n * m, np.float64)
    for cell in range(n * m):
        r, c = cell // m, cell % m
        if ends[r, c]:
            continue
        steepest = 0.0
        for dr in range(-1, 2):
            for dc in range(-1, 2):
                rr, cc = r + dr, c + dc
                if rr < 0 or cc < 0 or rr >= n or cc >= m or (dr == 0 and dc == 0):
                    continue
                fall = (ground[r, c] - ground[rr, cc]) / (1.4142135 if dr and dc else 1.0)
                if fall > steepest:
                    steepest = fall
                    down[cell] = rr * m + cc
    for cell in np.argsort(-ground.copy().ravel()):
        if down[cell] >= 0:
            area[down[cell]] += area[cell]
    return down, area


@njit(cache=True)
def limit_slope(height, pixel, steepest):
    """[height] brought down until no pixel is steeper than its [steepest] (a
    tangent) above another: two sweeps of a distance transform."""
    n, m = height.shape
    h = height.copy()
    for r in range(n):
        for c in range(m):
            v = h[r, c]
            straight = pixel * steepest[r, c]
            across = straight * 1.4142135
            if c > 0:
                v = min(v, h[r, c - 1] + straight)
            if r > 0:
                v = min(v, h[r - 1, c] + straight)
                if c > 0:
                    v = min(v, h[r - 1, c - 1] + across)
                if c < m - 1:
                    v = min(v, h[r - 1, c + 1] + across)
            h[r, c] = v
    for r in range(n - 1, -1, -1):
        for c in range(m - 1, -1, -1):
            v = h[r, c]
            straight = pixel * steepest[r, c]
            across = straight * 1.4142135
            if c < m - 1:
                v = min(v, h[r, c + 1] + straight)
            if r < n - 1:
                v = min(v, h[r + 1, c] + straight)
                if c < m - 1:
                    v = min(v, h[r + 1, c + 1] + across)
                if c > 0:
                    v = min(v, h[r + 1, c - 1] + across)
            h[r, c] = v
    return h

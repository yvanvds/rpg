"""How water runs over a height map, for the detailed ground (build_ground.py):
the loops that numpy has no words for, compiled by numba."""

import heapq

import numpy as np
from numba import njit

ACROSS = 1.4142135  # pixels from one to the next, diagonally


@njit(cache=True)
def flood(height, ends):
    """[height] (32-bit floats) with a way down from every pixel to one of the
    pixels in the mask [ends], or to the edge of the map (Barnes's priority
    flood). A hollow is drained through a cut in its rim, and filled only where
    it lies lower than the place it drains to."""
    n, m = height.shape
    step = np.float32(1e-3)
    ground = height.copy()
    parent = np.full(n * m, -1, np.int64)
    floor = np.empty(n * m, np.float32)  # what a pixel can be cut down to, and still drain
    done = np.zeros(n * m, np.bool_)
    heap = [(np.float32(0), np.int64(0))]
    heap.pop()
    for r in range(n):
        for c in range(m):
            if ends[r, c] or r == 0 or c == 0 or r == n - 1 or c == m - 1:
                heap.append((ground[r, c], np.int64(r * m + c)))
                floor[r * m + c] = ground[r, c]
                done[r * m + c] = True
    heapq.heapify(heap)
    while heap:
        level, cell = heapq.heappop(heap)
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
                    # Cut back along the way the water came.
                    ground[rr, cc] = max(ground[rr, cc], floor[other])
                    low, back = ground[rr, cc] - step, cell
                    while parent[back] >= 0 and ground[back // m, back % m] > low:
                        ground[back // m, back % m] = low
                        low -= step
                        back = parent[back]
                heapq.heappush(heap, (max(ground[rr, cc], level), np.int64(other)))
    return ground


@njit(cache=True)
def fill(height, ends, step):
    """[height] with its hollows filled, to where they run over, and [step]
    metres a pixel more behind that, as if streams had filled them."""
    n, m = height.shape
    ground = height.copy()
    done = ends.copy()
    heap = [(np.float32(0), np.int64(0))]
    heap.pop()
    for r in range(n):
        for c in range(m):
            if ends[r, c] or r == 0 or c == 0 or r == n - 1 or c == m - 1:
                heap.append((ground[r, c], np.int64(r * m + c)))
                done[r, c] = True
    heapq.heapify(heap)
    while heap:
        level, cell = heapq.heappop(heap)
        r, c = cell // m, cell % m
        for dr in range(-1, 2):
            for dc in range(-1, 2):
                rr, cc = r + dr, c + dc
                if rr < 0 or cc < 0 or rr >= n or cc >= m or done[rr, cc]:
                    continue
                done[rr, cc] = True
                ground[rr, cc] = max(ground[rr, cc], np.float32(level + step * (ACROSS if dr and dc else 1.0)))
                heapq.heappush(heap, (ground[rr, cc], np.int64(rr * m + cc)))
    return ground


@njit(cache=True)
def run_water(ground, ends):
    """Over [ground] without hollows: (the pixel each one drains to, -1 at an
    end, and how many pixels drain through each)."""
    n, m = ground.shape
    down = np.full(n * m, -1, np.int64)
    drained = np.ones(n * m, np.float64)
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
                fall = (ground[r, c] - ground[rr, cc]) / (ACROSS if dr and dc else 1.0)
                if fall > steepest:
                    steepest = fall
                    down[cell] = rr * m + cc
    for cell in np.argsort(-ground.copy().ravel(), kind="mergesort"):
        if down[cell] >= 0:
            drained[down[cell]] += drained[cell]
    return down, drained


# The pixels round one, on one side of it, and how far they are: also those a
# knight's move away, because with only the nearest eight a slope that slides
# gets eight flat sides.
_ROUND = np.array([(0, 1), (1, 0), (1, 1), (1, -1), (1, 2), (2, 1), (1, -2), (2, -1)])
_FAR = np.hypot(_ROUND[:, 0], _ROUND[:, 1]).astype(np.float32)


@njit(cache=True)
def limit_slope(height, pixel, steepest):
    """[height] brought down until no pixel is steeper than its [steepest] (a
    tangent) above another: two sweeps of a distance transform."""
    n, m = height.shape
    h = height.copy()
    for way in (-1, 1):
        for i in range(n) if way < 0 else range(n - 1, -1, -1):
            for j in range(m) if way < 0 else range(m - 1, -1, -1):
                low, rise = h[i, j], np.float32(pixel) * steepest[i, j]
                for k in range(len(_FAR)):
                    r, c = i + way * _ROUND[k, 0], j + way * _ROUND[k, 1]
                    if 0 <= r < n and 0 <= c < m:
                        low = min(low, h[r, c] + rise * _FAR[k])
                h[i, j] = low
    return h


def is_near(points, x0, z0, pixel, count, reach):
    """Whether any place of a grid can lie within [reach] metres of the line through [points]."""
    low, high = points[:, :2].min(axis=0) - reach, points[:, :2].max(axis=0) + reach
    last = (count - 1) * pixel
    return bool(low[0] <= x0 + last and low[1] <= z0 + last and high[0] >= x0 and high[1] >= z0)


@njit(cache=True)
def along_line(points, x0, z0, pixel, count, reach):
    """For the pixels of a grid: (metres to the nearest place on the line
    through [points], infinity beyond [reach]; and, as a last axis, all the values that the
    points have there after their x and z, and last how far to the right of the line the pixel
    lies, looking along it: 1 straight to the right, and -1 to the left)."""
    more = points.shape[1] - 2
    distance, values = np.full((count, count), np.inf), np.zeros((count, count, more + 1))
    for i in range(len(points) - 1):
        a, b = points[i], points[i + 1]
        c0 = max(int(np.floor((min(a[0], b[0]) - reach - x0) / pixel)), 0)
        c1 = min(int(np.ceil((max(a[0], b[0]) + reach - x0) / pixel)) + 1, count)
        r0 = max(int(np.floor((min(a[1], b[1]) - reach - z0) / pixel)), 0)
        r1 = min(int(np.ceil((max(a[1], b[1]) + reach - z0) / pixel)) + 1, count)
        dx, dz = b[0] - a[0], b[1] - a[1]
        length = dx * dx + dz * dz
        for r in range(r0, r1):
            z = z0 + r * pixel
            for c in range(c0, c1):
                x = x0 + c * pixel
                t = 0.0 if length == 0 else min(max(((x - a[0]) * dx + (z - a[1]) * dz) / length, 0.0), 1.0)
                ox, oz = x - a[0] - t * dx, z - a[1] - t * dz
                d = np.sqrt(ox * ox + oz * oz)
                if d <= reach and d < distance[r, c]:
                    distance[r, c] = d
                    for k in range(more):
                        values[r, c, k] = a[2 + k] + t * (b[2 + k] - a[2 + k])
                    values[r, c, more] = (dx * oz - dz * ox) / max(np.sqrt(length) * d, 1e-9)
    return distance, values


@njit(cache=True)
def mark_near(marked, points, x0, z0, pixel):
    """Marks the pixels of the square mask [marked] that lie as near to one of [points] as its
    third value says, in metres."""
    count = len(marked)
    for i in range(len(points)):
        x, z, reach = points[i]
        for r in range(max(int(np.ceil((z - reach - z0) / pixel)), 0), min(int((z + reach - z0) / pixel) + 1, count)):
            for c in range(max(int(np.ceil((x - reach - x0) / pixel)), 0), min(int((x + reach - x0) / pixel) + 1, count)):
                if (x0 + c * pixel - x) ** 2 + (z0 + r * pixel - z) ** 2 <= reach * reach:
                    marked[r, c] = True

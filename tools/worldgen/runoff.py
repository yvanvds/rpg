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
            across = straight * ACROSS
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
            across = straight * ACROSS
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


@njit(cache=True)
def along_line(points, x0, z0, pixel, count, reach):
    """For the pixels of a grid: (metres to the nearest place on the line
    through [points], infinity beyond [reach]; and the third and the fourth
    value of the points there)."""
    distance = np.full((count, count), np.inf)
    third, fourth = np.zeros((count, count)), np.zeros((count, count))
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
                    third[r, c] = a[2] + t * (b[2] - a[2])
                    fourth[r, c] = a[3] + t * (b[3] - a[3])
    return distance, third, fourth

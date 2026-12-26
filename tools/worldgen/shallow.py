"""How shallow water runs over a bed, for the rapids of the wide rivers (rapids.py, #374): the shallow-water equations on a
grid of squares, row by row down the river. It runs on until the water no longer changes, and gives the mean of the last seconds, so what
stands still in it is left: the water piles up before a stone, falls away beside it, and leaves a hole and a wave behind it.

First order, with the hydrostatic reconstruction of Audusse et al. (2004), so that still water stays still over any bed, and the
HLLC fluxes of Toro. The rock and the banks are just a high bed.
"""

import math

import numpy as np
from numba import njit, prange

G = 9.81
DRY = 1e-3  # metres of water: with less a place is dry


@njit(cache=True)
def _flux(h1, u1, v1, h2, u2, v2):
    """What goes through a side, by the water on either side of it: (water, momentum across the side, momentum along it)."""
    if h1 <= DRY and h2 <= DRY:
        return 0.0, 0.0, 0.0
    c1, c2 = math.sqrt(G * h1), math.sqrt(G * h2)
    if h1 <= DRY:
        s1, s2 = u2 - 2 * c2, u2 + c2
    elif h2 <= DRY:
        s1, s2 = u1 - c1, u1 + 2 * c1
    else:
        s1, s2 = min(u1 - c1, u2 - c2), max(u1 + c1, u2 + c2)
    q1, q2 = h1 * u1, h2 * u2
    p1, p2 = q1 * u1 + 0.5 * G * h1 * h1, q2 * u2 + 0.5 * G * h2 * h2
    if s1 >= 0.0:
        water, across = q1, p1
    elif s2 <= 0.0:
        water, across = q2, p2
    else:
        water = (s2 * q1 - s1 * q2 + s1 * s2 * (h2 - h1)) / (s2 - s1)
        across = (s2 * p1 - s1 * p2 + s1 * s2 * (q2 - q1)) / (s2 - s1)
    return water, across, water * (v1 if water >= 0.0 else v2)


@njit(cache=True, parallel=True)
def _step(bed, h, u, v, pixel, dt, rough, into, out_level, new_h, new_u, new_v):
    rows, columns = bed.shape
    ratio = dt / pixel
    for r in prange(rows):
        for c in range(columns):
            here_h, here_u, here_v, here_bed = h[r, c], u[r, c], v[r, c], bed[r, c]
            level = here_h + here_bed
            water = down = aside = 0.0
            for side in range(4):
                nr, nc = r + (side == 1) - (side == 0), c + (side == 3) - (side == 2)
                if nr < 0:
                    # The river comes in.
                    there_bed, there_h, there_u, there_v = here_bed, here_h, into[c] / max(here_h, 0.1), 0.0
                elif nr >= rows:
                    # And runs out at that level.
                    there_bed, there_h, there_u, there_v = here_bed, max(out_level - here_bed, 0.0), here_u, here_v
                elif nc < 0 or nc >= columns:
                    there_bed, there_h, there_u, there_v = here_bed, here_h, here_u, -here_v
                else:
                    there_bed, there_h, there_u, there_v = bed[nr, nc], h[nr, nc], u[nr, nc], v[nr, nc]
                top = max(here_bed, there_bed)
                mine, theirs = max(level - top, 0.0), max(there_h + there_bed - top, 0.0)
                push = 0.5 * G * (here_h * here_h - mine * mine)
                if side == 0:
                    w, a, b = _flux(theirs, there_u, there_v, mine, here_u, here_v)
                    water += w
                    down += a + push
                    aside += b
                elif side == 1:
                    w, a, b = _flux(mine, here_u, here_v, theirs, there_u, there_v)
                    water -= w
                    down -= a + push
                    aside -= b
                elif side == 2:
                    w, a, b = _flux(theirs, there_v, there_u, mine, here_v, here_u)
                    water += w
                    aside += a + push
                    down += b
                else:
                    w, a, b = _flux(mine, here_v, here_u, theirs, there_v, there_u)
                    water -= w
                    aside -= a + push
                    down -= b
            deep = here_h + ratio * water
            if deep <= DRY:
                new_h[r, c], new_u[r, c], new_v[r, c] = max(deep, 0.0), 0.0, 0.0
                continue
            fast, slant = (here_h * here_u + ratio * down) / deep, (here_h * here_v + ratio * aside) / deep
            slows = 1.0 + dt * G * rough[r, c] ** 2 * math.sqrt(fast * fast + slant * slant) / max(deep, 0.05) ** (4.0 / 3.0)
            new_h[r, c], new_u[r, c], new_v[r, c] = deep, fast / slows, slant / slows


def run(bed, level, into, rough, pixel, seconds, mean_of):
    """The water on [bed], [pixel] metres apart, from [level] at first: (its level, its speed down the river and aside), the mean of the last
    [mean_of] of so many [seconds]. [into] is how much comes in at the first row, in m² a second at each place, and it leaves
    at the level that the last row has at first. [rough] is Manning's number."""
    h = np.maximum(level - bed, 0.0)
    u = np.where(h > DRY, into / np.maximum(h, 0.3), 0.0)
    v = np.zeros(h.shape)
    new = [np.empty(h.shape) for _ in range(3)]
    sums, weight, time = [np.zeros(h.shape) for _ in range(3)], 0.0, 0.0
    out_level = float(level[-1].max())
    while time < seconds:
        dt = 0.42 * pixel / float((np.maximum(np.abs(u), np.abs(v)) + np.sqrt(G * h)).max())
        _step(bed, h, u, v, pixel, dt, rough, into, out_level, *new)
        (h, u, v), new = new, [h, u, v]
        time += dt
        if time > seconds - mean_of:
            for total, values in zip(sums, (h, h * u, h * v)):
                total += dt * values
            weight += dt
    h = sums[0] / weight
    return h + bed, *(np.where(h > 0.02, total / weight / np.maximum(h, 0.02), 0.0) for total in sums[1:])

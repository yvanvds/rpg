#!/usr/bin/env python3
"""Makes the shapes of the rocks for which there is no scan (#417; docs/design/trees-and-foliage.md, "Rocks"): plates of slate, towers and
arches of sandstone, tors, ledges and sea stacks; of the ice of the Frostspine (#419); and of the termite mounds and the bones of the Ochre Waste (#415). tools/generate_rocks.gd and tools/generate_wonders.gd make the assets of them, and run this first where one is missing.

    tools/generate_rock_shapes.py                  # those that are not in the cache
    tools/generate_rock_shapes.py --only sand_arch # one of them, anew (repeatable)
    tools/generate_rock_shapes.py --all            # all, anew

Each is a solid that a few lines describe (SHAPES), as the distance to its surface: blocks with worn edges, beds of stone one over
another, and what wind and water took away. Of that this takes the surface, with how much sky each place sees and how
much it is an edge, and writes it in the cache, ~/.cache/rpg-worldgen/shapes/<id>.shape: how many corners and how many
faces there are (int32), and of the corners their place, their normal and those two (float32), and the faces (int32).

Metres, y up; the ground is at y = 0, and what is below that is for a slope. The same settings give the same shape.
It needs the environment of tools/worldgen/build_ground.py.
"""

import argparse
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "worldgen"))

import ground_env  # noqa: E402

PROG = "generate_rock_shapes.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numba  # noqa: E402
import numpy as np  # noqa: E402
from scipy import ndimage  # noqa: E402

CACHE = os.path.expanduser(os.path.join("~", ".cache", "rpg-worldgen", "shapes"))


# -- What a solid is made of -----------------------------------------------------

@numba.njit(cache=True)
def _hash(i, j, k, seed):
    h = (i * 0x27D4EB2D ^ j * 0x165667B1 ^ k * 0x9E3779B1 ^ seed * 0x3C6EF372) & 0xFFFFFFFF
    h = ((h ^ (h >> 15)) * 0x85EBCA6B) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 0xC2B2AE35) & 0xFFFFFFFF
    return (h ^ (h >> 16)) / 4294967296.0


@numba.njit(cache=True, parallel=True)
def _noise(x, y, z, seed, octaves):
    found = np.empty(x.size, np.float32)
    for n in numba.prange(x.size):
        total, weight, weights, scale = 0.0, 1.0, 0.0, 1.0
        for octave in range(octaves):
            a, b, c = x[n] * scale, y[n] * scale, z[n] * scale
            i, j, k = int(np.floor(a)), int(np.floor(b)), int(np.floor(c))
            u, v, w = a - i, b - j, c - k
            u = u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
            v = v * v * v * (v * (v * 6.0 - 15.0) + 10.0)
            w = w * w * w * (w * (w * 6.0 - 15.0) + 10.0)
            value = 0.0
            for di in range(2):
                for dj in range(2):
                    for dk in range(2):
                        value += (u if di else 1.0 - u) * (v if dj else 1.0 - v) * (w if dk else 1.0 - w) * _hash(i + di, j + dj, k + dk, seed + 101 * octave)
            total += weight * (2.0 * value - 1.0)
            weights += weight
            weight *= 0.5
            scale *= 2.03
        found[n] = total / weights
    return found


def noise(p, metres, seed, octaves=3):
    """From -1 to 1, in lumps of about so many [metres]: one number or one for each axis."""
    x, y, z = (np.ravel(axis / size).astype(np.float64) for axis, size in zip(p, np.broadcast_to(metres, 3)))
    return _noise(x, y, z, seed, octaves).reshape(p[0].shape)


def turned(p, yaw=0.0, tilt=0.0, roll=0.0):
    """[p] in the axes of something that is turned about y, then tilted about z and rolled about x, in degrees."""
    x, y, z = p
    for angle, which in ((yaw, "y"), (tilt, "z"), (roll, "x")):
        c, s = np.cos(np.radians(angle)), np.sin(np.radians(angle))
        if which == "y":
            x, z = c * x + s * z, c * z - s * x
        elif which == "z":
            x, y = c * x + s * y, c * y - s * x
        else:
            y, z = c * y + s * z, c * z - s * y
    return x, y, z


def moved(p, x=0.0, y=0.0, z=0.0):
    return p[0] - x, p[1] - y, p[2] - z


def both(a, b, soft):
    """What is in either, with the corner between them filled over so many metres."""
    h = np.clip(0.5 + 0.5 * (b - a) / soft, 0.0, 1.0)
    return b * (1.0 - h) + a * h - soft * h * (1.0 - h)


def within(a, b, soft):
    """What is in both, with a worn edge."""
    return -both(-a, -b, soft)


def block(p, half, worn):
    """A block that reaches [half] so far to each side, with edges [worn] round."""
    q = [np.abs(axis) - (size - worn) for axis, size in zip(p, half)]
    outside = np.sqrt(sum(np.maximum(axis, 0.0) ** 2 for axis in q))
    return outside + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0.0) - worn


def ball(p, radii):
    q = np.sqrt(sum((axis / size) ** 2 for axis, size in zip(p, radii)))
    return (q - 1.0) * min(radii)


def broken(p, radii, faces, seed, worn=0.06, least=0.7):
    """A stone that broke on [faces] flat faces, with edges [worn] so much."""
    chance = np.random.default_rng(seed)
    ways = []
    for i in range(faces):
        # Spread evenly round it, and then shifted.
        high = 1.0 - 2.0 * (i + 0.5) / faces
        turn = 2.399963 * i
        way = np.array([np.sqrt(1.0 - high * high) * np.cos(turn), high, np.sqrt(1.0 - high * high) * np.sin(turn)]) + 0.35 * chance.normal(size=3)
        ways.append((way / np.linalg.norm(way), chance.uniform(least, 1.0)))
    q = [axis / size for axis, size in zip(p, radii)]
    found = None
    for way, far in ways:
        side = sum(axis * part for axis, part in zip(q, way)) - far
        found = side if found is None else within(found, side, worn)
    return found * min(radii)


def beds(p, thick, radii, sides, seed, uneven, groove, taper=0.0, from_=0.0, to=1.0):
    """Beds of stone one over another along y, each about so [thick], from [from_] to [to]. Seen from above it has so many [sides], and each bed ends a little
    elsewhere, up to [uneven] metres; between two of them is a [groove]. With [taper] the higher ones are smaller, so much for each metre."""
    x, y, z = p
    chance = np.random.default_rng(seed)
    # No side is straight: it broke off in chips, others in each bed.
    size = min(radii)
    level = np.floor(y / thick + 0.5) * thick * 3.0
    x, z = (axis + 0.17 * size * noise((x, y * 0.3, z), 0.9 * size, seed + 11 * i, 2) + 0.075 * size * noise((x, level, z), 0.3 * size, seed + 11 * i + 5, 2) for i, axis in enumerate((x, z)))
    along = y / thick + 0.45 * np.sin(1.7 * y / thick + seed) + 0.3 * np.sin(0.61 * y / thick + 2.0 * seed)
    layer = np.floor(along).astype(np.int64)
    part = along - layer
    least = int(layer.min())
    count = int(layer.max()) - least + 1
    found = None
    # The beds that are hard stand out all round.
    hard = 0.8 * uneven * chance.uniform(-1.0, 1.0, count)
    for side in range(sides):
        turn = 2.0 * np.pi * (side + chance.uniform(-0.3, 0.3)) / sides
        c, s = np.cos(turn), np.sin(turn)
        far = np.hypot(radii[0] * c, radii[1] * s) * chance.uniform(0.86, 1.06)
        ends = far + hard + uneven * chance.uniform(-1.0, 1.0, count)
        one = x * c + z * s - ends[layer - least] + taper * (y - from_)
        found = one if found is None else np.maximum(found, one)
    edge = np.minimum(part, 1.0 - part) * thick
    found = found + groove * np.exp(-((edge / (0.12 * thick + 0.015)) ** 2))
    return np.maximum(np.maximum(found, y - to), from_ - y)


def joint(d, p, way, at, wide, deep, seed, bends=0.25):
    """Opens a crack in [d], [deep] metres in from the surface, along the plane that faces [way], [at] so many metres from the middle."""
    way = np.array(way, np.float64)
    way /= np.linalg.norm(way)
    away = np.abs(sum(axis * part for axis, part in zip(p, way)) - at + bends * noise(p, 2.2, seed, 2))
    return np.maximum(d, np.minimum(wide - away, d + deep))


def smooth(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def weathered(d, p, seed, large=(0.0, 1.0), small=(0.0, 0.3)):
    """[d] with bumps: how high and how wide they are."""
    if large[0]:
        d = d - large[0] * noise(p, large[1], seed, 3)
    if small[0]:
        d = d - small[0] * noise(p, small[1], seed + 7, 3)
    return d


def strata(p, thick, seed, tilt=(0.0, 0.0), bends=0.35):
    """How hard the bed is at each place, from -1 to 1: soft ones go smoothly over in hard ones, thick and thin."""
    x, y, z = p
    level = y + tilt[0] * x + tilt[1] * z + bends * noise(p, (5.0, 9.0, 5.0), seed + 3, 2)
    zero = np.zeros_like(level)
    return np.clip(1.5 * noise((level, zero, zero), thick, seed, 2) + 0.7 * noise((level, zero + 5.0, zero), thick * 0.24, seed + 1, 2), -1.0, 1.0)


# -- Granite: blocks with round edges along its joints ---------------------------

def granite_tor(p):
    q = moved(p, *(0.42 * noise(p, 2.0, seed, 2) for seed in (1, 2, 3)))
    d = block(turned(moved(q, 0, 0.4, 0), 12, 2, 0), (2.5, 1.3, 1.9), 0.5)
    d = both(d, block(turned(moved(q, 0.35, 2.35, 0.1), -9, -4, 3), (1.95, 0.78, 1.7), 0.46), 0.1)
    d = both(d, block(turned(moved(q, -0.35, 3.75, -0.15), 31, 3, -4), (1.6, 0.74, 1.35), 0.46), 0.1)
    d = both(d, block(turned(moved(q, 0.05, 5.05, 0.1), -14, 6, 4), (1.15, 0.66, 0.95), 0.42), 0.09)
    d = both(d, block(turned(moved(q, 2.5, 0.1, 1.2), 40, 5, 0), (1.1, 0.8, 0.95), 0.4), 0.08)
    return weathered(d, p, 11, (0.09, 0.9), (0.022, 0.2))


def granite_split(p):
    q = moved(p, *(0.4 * noise(p, 2.2, seed, 2) for seed in (4, 5, 6)))
    d = block(turned(moved(q, -1.35, 1.25, 0), 4, 5, 0), (1.5, 1.95, 1.75), 0.5)
    d = both(d, block(turned(moved(q, 1.85, 1.05, 0.15), -5, -11, 2), (1.45, 1.8, 1.65), 0.5), 0.05)
    return weathered(d, p, 12, (0.1, 1.0), (0.022, 0.2))


def granite_house(p):
    q = moved(p, *(0.5 * noise(p, 3.0, seed, 2) for seed in (7, 8, 9)))
    d = broken(moved(q, 0, 2.1, 0), (4.6, 4.0, 3.9), 13, 24, 0.13, 0.74)
    d = joint(d, p, (0.1, 1, 0.12), 2.5, 0.05, 0.5, 21)
    d = joint(d, p, (1, 0.1, 0.35), 0.7, 0.045, 0.45, 22)
    return weathered(d, p, 13, (0.13, 1.5), (0.03, 0.26))


def granite_spire(p):
    q = moved(p, *(0.42 * noise(p, 2.4, seed, 2) for seed in (31, 32, 33)))
    d = None
    for x, z, wide, deep, high, turn, tilt in ((0, 0, 1.35, 1.15, 10.4, 10, 3), (1.7, 0.5, 1.0, 1.05, 7.2, 28, -4), (-1.55, 0.35, 0.95, 1.1, 5.4, -20, 6), (0.4, 1.7, 1.1, 0.9, 4.2, 5, 0), (-0.4, -1.5, 1.2, 0.85, 6.3, 40, 2)):
        at = turned(moved(q, x, 0, z), turn, tilt, 0)
        one = block(moved((at[0] * (1 + 0.035 * np.maximum(at[1], 0)), at[1], at[2] * (1 + 0.035 * np.maximum(at[1], 0))), 0, high / 2 - 1.2, 0), (wide, high / 2 + 1.2, deep), 0.3)
        one = np.maximum(one, 0.8 * (at[1] - high + 0.55 * (at[0] + 0.4 * at[2])))
        d = one if d is None else both(d, one, 0.07)
    for i, level in enumerate((1.9, 3.6, 5.6, 7.9)):
        d = joint(d, p, (0.12 * (-1) ** i, 1, 0.1), level, 0.035, 0.3, 40 + i)
    return weathered(d, p, 14, (0.12, 1.2), (0.025, 0.22))


def granite_balance(p):
    q = moved(p, *(0.5 * noise(p, 2.6, seed, 2) for seed in (51, 52, 53)))
    d = broken(turned(moved(q, 0, 0.0, 0), 15, 0, 0), (4.0, 3.1, 3.3), 13, 54, 0.22, 0.8)
    d = both(d, block(turned(moved(q, -0.9, 2.4, 0.2), 30, 6, 2), (1.7, 1.0, 1.5), 0.6), 0.3)
    top = broken(turned(moved(q, -0.5, 5.7, 0), 20, 12, -5), (3.3, 2.75, 2.7), 14, 57, 0.26, 0.82)
    d = both(d, top, 0.1)
    return weathered(d, p, 15, (0.14, 1.4), (0.028, 0.24))


def granite_arch(p):
    q = moved(p, *(1.1 * noise(p, 5.0, seed, 3) for seed in (61, 62, 63)))
    d = broken(moved(q, -5.6, 2.0, 0), (7.0, 9.4, 3.8), 14, 64, 0.16, 0.78)
    d = both(d, broken(moved(q, 5.6, 1.0, 0.5), (7.6, 9.0, 4.2), 15, 65, 0.16, 0.78), 0.4)
    d = both(d, broken(turned(moved(q, 0.4, 8.0, 0), 5, -7, 0), (7.4, 3.6, 3.0), 13, 66, 0.18, 0.8), 0.5)
    d = both(d, broken(moved(q, 11.6, 0.2, -1.2), (3.0, 2.9, 3.0), 13, 67, 0.2, 0.8), 0.2)
    d = both(d, broken(moved(q, -12.0, 0.0, 1.2), (2.6, 2.4, 2.8), 12, 68, 0.2, 0.8), 0.2)
    hole = ball(moved(moved(p, *(0.9 * noise(p, 3.6, seed, 3) for seed in (71, 72, 73))), 0.6, 0.6, 0), (4.4, 7.0, 40.0))
    d = within(d, -hole, 0.35)
    for i, (way, at) in enumerate((((0.1, 1, 0), 3.4), ((-0.12, 1, 0.1), 7.4), ((1, 0.2, 0), -6.4), ((1, -0.25, 0.1), 6.6), ((1, 0.3, 0.2), 1.6))):
        d = joint(d, p, way, at, 0.07, 0.7, 70 + i, 0.7)
    return weathered(d, p, 16, (0.26, 2.2), (0.05, 0.42))


# -- Slate: thin plates, lying, leaning and standing -----------------------------

def slate_plate_a(p):
    q = turned(p, 15, 7, 3)
    d = beds(moved(q, 0, 0.02, 0), 0.055, (0.95, 0.66), 6, 3, 0.05, 0.012, 0.0, -0.16, 0.15)
    return weathered(d, p, 21, (0.012, 0.5), (0.004, 0.1))


def slate_plate_b(p):
    q = turned(p, -30, -10, 4)
    d = beds(moved(q, 0, 0.0, 0), 0.07, (0.8, 0.8), 5, 8, 0.09, 0.014, 0.1, -0.2, 0.2)
    other = beds(turned(moved(q, 0.5, 0.2, 0.3), 50, 9, -6), 0.05, (0.55, 0.42), 5, 5, 0.03, 0.01, 0.0, -0.04, 0.06)
    return weathered(np.minimum(d, other), p, 22, (0.012, 0.5), (0.004, 0.1))


def slate_stone(p):
    q = turned(moved(p, 0, 0.16, 0), 0, 34, 10)
    d = beds(q, 0.09, (0.5, 0.36), 6, 12, 0.05, 0.014, 0.12, -0.3, 0.3)
    return weathered(d, p, 23, (0.014, 0.4), (0.005, 0.1))


def _standing(p, plates, seed):
    """Plates of slate that stand on their edges: of each where it is along x, how wide and how high it is, how thick, and how it leans."""
    d = None
    for i, (at, off, wide, high, thick, leans, turn) in enumerate(plates):
        # Its beds are along x: what was y goes along the plate.
        x, y, z = turned(moved(p, at, 0, off), turn, leans, 0)
        one = beds((y - 0.32 * high, x, z), 0.075, (0.72 * high, wide), 7, seed + i, 0.09, 0.016, 0.0, -thick, thick)
        d = one if d is None else np.minimum(d, one)
    return d


def slate_upright_a(p):
    d = _standing(p, ((0, 0, 0.72, 2.1, 0.13, 14, 0), (0.42, 0.3, 0.6, 1.4, 0.1, 19, 6), (-0.36, -0.25, 0.55, 1.05, 0.09, 11, -5)), 31)
    return weathered(d, p, 24, (0.02, 0.7), (0.005, 0.12))


def slate_upright_b(p):
    d = _standing(p, ((0, 0, 1.0, 2.7, 0.2, 22, 0), (0.62, -0.5, 0.75, 1.7, 0.12, 26, 4), (0.95, 0.5, 0.6, 1.2, 0.1, 30, -6), (-0.5, 0.45, 0.7, 1.9, 0.12, 18, 5)), 47)
    return weathered(d, p, 25, (0.025, 0.8), (0.005, 0.12))


def slate_rib(p):
    d = None
    chance = np.random.default_rng(5)
    for i in range(13):
        at = -2.4 + 0.42 * i
        high = (3.7 - 0.16 * (i - 5.0) ** 2 * 0.55) * chance.uniform(0.72, 1.12)
        one = _standing(p, ((at, chance.uniform(-1.1, 1.1), chance.uniform(2.3, 4.2), max(high, 1.0), chance.uniform(0.18, 0.32), 38 + chance.uniform(-2, 2), chance.uniform(-2, 2)),), 60 + i)
        d = one if d is None else np.minimum(d, one)
    return weathered(d, p, 26, (0.05, 1.4), (0.012, 0.22))


def slate_needle(p):
    d = _standing(p, ((0, 0, 2.7, 15.5, 0.62, 7, 0), (1.15, 0.9, 2.3, 11.0, 0.5, 9, 3), (-1.1, -0.6, 2.4, 8.6, 0.45, 5, -4), (2.2, -0.9, 1.9, 6.6, 0.42, 12, 2), (-2.05, 0.8, 2.0, 5.2, 0.4, 3, 4), (3.2, 0.6, 2.2, 3.8, 0.42, 16, -3), (-3.0, -0.4, 2.0, 2.6, 0.38, 0, 2)), 81)
    return weathered(d, p, 27, (0.09, 1.8), (0.02, 0.3))


# -- Ironstone: beds with sharp edges, of which the hard ones stand out ----------

def iron_block(p):
    q = turned(moved(p, 0, 0.4, 0), 10, 9, 5)
    d = beds(q, 0.24, (1.15, 0.85), 5, 15, 0.07, 0.03, 0.04, -0.9, 0.95)
    d = joint(d, p, (1, 0.05, 0.3), 0.2, 0.016, 0.2, 5, 0.1)
    return weathered(d, p, 31, (0.035, 0.7), (0.012, 0.14))


def iron_ledge(p):
    q = turned(p, 0, 5, -3)
    d = beds(q, 0.42, (3.6, 2.4), 7, 23, 0.26, 0.07, 0.22, -1.4, 2.3)
    d = joint(d, p, (1, 0, 0.25), 0.8, 0.035, 0.6, 6)
    d = joint(d, p, (0.3, 0, 1), -0.4, 0.03, 0.5, 7)
    d = joint(d, p, (1, 0.1, -0.5), -1.7, 0.03, 0.5, 8)
    return weathered(d, p, 32, (0.08, 1.2), (0.02, 0.2))


def iron_butte(p):
    q = moved(p, *(0.2 * noise(p, 3.0, seed, 2) for seed in (91, 92, 93)))
    d = beds(turned(q, 0, 3, 2), 0.75, (3.7, 3.0), 8, 37, 0.36, 0.12, 0.13, -1.8, 9.0)
    d = joint(d, p, (1, 0, 0.2), 0.6, 0.06, 0.9, 9, 0.5)
    d = joint(d, p, (0.2, 0, 1), 0.3, 0.05, 0.8, 10, 0.5)
    d = np.maximum(d, 0.8 * (p[1] - 7.7 + 0.5 * p[0]))
    return weathered(d, p, 33, (0.14, 1.6), (0.03, 0.25))


def iron_arch(p):
    q = moved(p, *(0.4 * noise(p, 4.0, seed, 2) for seed in (95, 96, 97)))
    d = beds(turned(q, 6, 4, 0), 0.95, (10.5, 3.4), 8, 43, 0.42, 0.16, 0.16, -2.2, 11.8)
    hole = ball(moved(q, 1.2, 1.9, 0), (5.0, 6.2, 30.0))
    hole = hole + 0.35 * strata(p, 1.3, 44)
    d = within(d, -hole, 0.25)
    for i, (way, at) in enumerate((((1, 0, 0.2), -6.6), ((1, 0.1, 0), 7.8), ((1, 0.2, 0.1), 1.9))):
        d = joint(d, p, way, at, 0.07, 0.9, 45 + i, 0.5)
    return weathered(d, p, 34, (0.22, 2.2), (0.045, 0.36))


# -- Sandstone: carved by the wind, most in its soft beds and near the ground ----

def _carved(p, wide, seed, hard, thick=1.1, bumps=0.1):
    """A tower: how [wide] it is at each height, and how much its beds stand out."""
    bend = 0.22 * noise((p[0] * 0, p[1], p[2] * 0), 2.6, seed + 5, 2)
    x, z = p[0] - bend, p[2] - 0.6 * bend
    turn = np.arctan2(z, x)
    out = 1.0 + 0.13 * np.sin(2.0 * turn + seed) + 0.08 * np.sin(3.0 * turn + 2.0 * seed)
    x, z = (axis + 0.42 * wide * noise(p, (1.9, 2.6, 1.9), seed + 31 + i, 2) for i, axis in enumerate((x, z)))
    d = np.hypot(x, z) - wide * out
    d = d - hard * strata(p, thick, seed)
    return 0.75 * weathered(d, p, seed + 20, (bumps, 1.1), (0.015, 0.2))


def _by_height(y, points):
    heights, widths = np.array(points, np.float64).T
    fine = np.linspace(heights[0], heights[-1], 240)
    smooth = ndimage.gaussian_filter1d(np.interp(fine, heights, widths), 5, mode="nearest")
    return np.interp(y, fine, smooth)


def _cap(p, radii, seed):
    """The block of harder stone that keeps the rain off a tower."""
    q = turned(moved(p, *(0.22 * noise(p, 1.4, seed + i, 2) for i in range(3))), 37.0 * seed, 5, -4)
    d = broken(q, radii, 13, seed, 0.14, 0.76)
    return 0.8 * weathered(d - 0.09 * strata(p, 0.5, seed + 3), p, seed + 4, (0.06, 0.9), (0.015, 0.18))


def sand_hoodoo_a(p):
    y = p[1]
    wide = _by_height(y, ((-2, 2.6), (0, 1.9), (1.1, 1.05), (2.4, 0.72), (3.6, 0.92), (4.5, 0.62), (5.4, 0.8), (5.9, 0.7)))
    d = np.maximum(_carved(p, wide, 3, 0.16), y - 5.8)
    return both(d, _cap(moved(p, 0.2, 6.05, -0.1), (1.75, 0.95, 1.4), 5), 0.12)


def sand_hoodoo_b(p):
    d = None
    for x, z, high, wide, seed in ((0, 0, 5.4, 1.0, 13), (1.9, 0.7, 3.9, 0.85, 17), (-1.5, 1.0, 2.7, 0.8, 23)):
        q = moved(p, x, 0, z)
        y = q[1] / high
        widths = _by_height(y, ((-0.4, 2.0 * wide), (0, 1.6 * wide), (0.22, 0.86 * wide), (0.5, 0.66 * wide), (0.7, 0.78 * wide), (0.86, 0.6 * wide)))
        one = np.maximum(_carved(q, widths, seed, 0.12), q[1] - 0.86 * high)
        one = both(one, _cap(moved(q, 0.1, 0.88 * high, 0), (1.35 * wide, 0.62 * wide, 1.1 * wide), seed), 0.1)
        d = one if d is None else both(d, one, 0.35)
    return d


def sand_mushroom(p):
    y = p[1]
    wide = _by_height(y, ((-1.5, 1.9), (0, 1.25), (0.7, 0.8), (1.5, 0.78), (2.0, 1.1), (2.4, 1.3)))
    d = np.maximum(_carved(p, wide, 41, 0.12, 0.7), y - 2.3)
    return both(d, _cap(moved(p, 0.25, 2.75, 0.1), (2.75, 1.05, 2.1), 42), 0.25)


def sand_yardang(p):
    x, y, z = p
    # Blunt where the wind comes from, and low and thin at its other end.
    along = np.clip((x + 6.0) / 12.5, 0.0, 1.0)
    high = 3.6 * np.minimum(along / 0.13, 1.0) ** 0.5 * (1.0 - 0.75 * np.clip((along - 0.25) / 0.75, 0, 1) ** 1.3)
    wide = 1.75 * np.minimum(along / 0.18, 1.0) ** 0.5 * (1.0 - 0.72 * np.clip((along - 0.2) / 0.8, 0, 1))
    up = np.clip(y / np.maximum(high, 0.2), 0.0, 1.0)
    narrow = 0.62 + 0.48 * np.clip(up / 0.3, 0, 1) - 0.62 * up ** 3
    side = np.abs(z - 0.35 * np.sin(0.5 * x)) - np.maximum(wide * narrow, 0.0)
    d = within(side, y - high, 0.4)
    d = np.maximum(d, np.abs(x) - 6.6)
    return 0.7 * weathered(d - 0.17 * strata(p, 0.8, 53, (0.05, 0.0)), p, 54, (0.12, (3.0, 0.8, 0.9)), (0.015, 0.2))


def sand_dome(p):
    q = moved(p, *(0.7 * noise(p, 5.0, seed, 2) for seed in (56, 57, 58)))
    d = ball(moved(q, 0, -1.2, 0), (6.6, 5.0, 5.2))
    d = both(d, ball(moved(q, 5.0, -1.0, 1.8), (3.7, 3.2, 3.3)), 0.8)
    d = both(d, ball(moved(q, -4.2, -1.4, -2.0), (3.6, 3.0, 3.0)), 0.8)
    return 0.8 * weathered(d - 0.16 * strata(p, 0.75, 59, (0.22, 0.12), 0.8), p, 60, (0.1, 1.6), (0.014, 0.2))


def sand_slab(p):
    q = turned(p, 0, 4, 3)
    d = beds(q, 0.11, (0.85, 0.6), 7, 62, 0.06, 0.02, 0.14, -0.25, 0.24)
    return weathered(d, p, 63, (0.03, 0.4), (0.006, 0.1))


def sand_arch(p):
    x, y, z = p
    q = moved(p, *(0.6 * noise(p, 5.5, seed, 2) for seed in (64, 65, 66)))
    # A ring that stands on the ground, thicker at its feet and thinnest beside its top.
    turn = np.arctan2(q[1] + 1.5, q[0] / 1.18)
    ring = np.hypot(q[0] / 1.18, q[1] + 1.5) - 13.0
    foot = np.abs(np.cos(turn)) ** 3
    thick = 1.9 + 2.7 * foot + 0.6 * np.exp(-((turn - 1.25) / 0.35) ** 2)
    flat = np.maximum(np.abs(q[2] + 0.12 * q[0]) - (1.7 + 2.2 * foot), 0.0)
    d = np.hypot(ring, 1.1 * flat) - thick
    d = both(d, ball(moved(q, -17.0, -1.0, 0.5), (6.4, 5.4, 5.0)), 1.6)
    d = both(d, ball(moved(q, 17.6, -1.0, -1.0), (5.0, 7.4, 4.4)), 1.4)
    return 0.75 * weathered(d - 0.33 * strata(p, 1.5, 67, (0.03, 0.02), 0.6), p, 68, (0.26, 2.6), (0.03, 0.4))


def sand_balance(p):
    y = p[1]
    wide = _by_height(y, ((-3, 5.2), (0, 3.5), (1.5, 2.2), (3.4, 1.25), (4.9, 0.8), (5.4, 0.72), (5.9, 1.0)))
    d = np.maximum(_carved(p, wide, 71, 0.2, 1.2, 0.14), y - 5.9)
    top = ball(turned(moved(p, 0.3, 7.6, 0), 20, 6, 0), (3.1, 2.25, 2.6))
    return both(d, 0.8 * weathered(top - 0.2 * strata(p, 0.9, 72), p, 73, (0.2, 1.8), (0.02, 0.24)), 0.2)


# -- The coast: worn round below, broken above -----------------------------------

def coast_round_a(p):
    q = moved(p, *(0.18 * noise(p, 1.3, seed, 2) for seed in (101, 102, 103)))
    d = broken(moved(q, 0, 0.42, 0), (1.25, 0.86, 0.95), 14, 104, 0.32, 0.8)
    return weathered(d, p, 105, (0.03, 0.6), (0.008, 0.12))


def coast_round_b(p):
    q = moved(p, *(0.14 * noise(p, 1.1, seed, 2) for seed in (106, 107, 108)))
    d = broken(moved(q, 0, 0.25, 0), (1.05, 0.62, 0.8), 11, 109, 0.36, 0.78)
    return weathered(d, p, 110, (0.03, 0.6), (0.008, 0.12))


def coast_ledge(p):
    q = turned(p, 0, 17, 5)
    d = beds(moved(q, 0, -0.2, 0), 0.34, (4.0, 2.3), 8, 111, 0.34, 0.07, 0.2, -2.6, 1.5)
    other = beds(turned(moved(p, 2.9, -0.2, 1.7), 25, 19, 3), 0.3, (2.3, 1.5), 7, 112, 0.24, 0.06, 0.2, -2.0, 1.2)
    d = np.minimum(d, other)
    d = joint(d, p, (0.3, 0, 1), 0.3, 0.05, 0.7, 113)
    d = joint(d, p, (1, 0, -0.2), -0.9, 0.05, 0.7, 114)
    return weathered(d, p, 115, (0.13, 1.1), (0.025, 0.2))


def _stack(p, columns, seed):
    """A tower that the sea left: upright pillars of rock that broke off at the top, undercut where the waves are, 0 to 2 m."""
    q = moved(p, *(1.0 * noise(p, 4.0, seed + i, 3) for i in range(3)))
    d = None
    for x, z, wide, deep, high, turn, tilt in columns:
        at = turned(moved(q, x, 0, z), turn, tilt, 0)
        slim = 1.0 + 0.016 * np.maximum(at[1], 0.0)
        one = block(moved((at[0] * slim, at[1], at[2] * slim), 0, high / 2 - 3.5, 0), (wide, high / 2 + 3.5, deep), 0.35)
        one = np.maximum(one, 0.75 * (at[1] - high + 0.5 * at[0] - 0.3 * at[2]))
        d = one if d is None else both(d, one, 0.12)
    for i in range(1, int(max(column[4] for column in columns) / 2.6)):
        d = joint(d, p, (0.14 * (-1) ** i, 1, 0.1), 2.6 * i, 0.05, 0.5, seed + 10 + i, 0.5)
    y = p[1]
    d = d - 0.28 * strata(p, 1.5, seed + 4, (0.12, 0.05)) + 0.5 * np.exp(-(((y - 1.2) / 1.0) ** 2)) - 0.9 * np.clip((0.2 - y) / 3.0, 0.0, 1.0)
    return 0.85 * weathered(d, p, seed + 5, (0.24, 1.7), (0.05, 0.34))


def coast_stack_a(p):
    return _stack(p, ((0, 0, 2.3, 2.0, 13.5, 10, 2), (2.3, 0.9, 1.7, 1.6, 9.4, 25, -4), (-1.9, 0.9, 1.5, 1.6, 7.2, -15, 5), (0.3, -1.9, 1.7, 1.3, 5.3, 5, 0)), 121)


def coast_stack_b(p):
    return _stack(p, ((0, 0, 3.4, 3.0, 23.0, 12, 2), (3.4, 1.2, 2.6, 2.4, 17.5, 30, -3), (-3.0, 1.0, 2.4, 2.6, 13.0, -18, 4), (0.6, -3.0, 2.8, 2.0, 10.0, 8, 0), (5.6, -1.0, 1.9, 2.0, 6.5, 20, -6), (-4.4, -1.8, 1.8, 1.9, 5.0, 0, 5)), 141)


def coast_arch(p):
    d = _stack(p, ((-9.5, 0, 3.3, 3.6, 15.5, 8, 3), (-4.6, 0.3, 3.6, 3.0, 17.0, -5, 2), (0.5, 0, 3.6, 2.8, 16.4, 4, -1), (5.4, 0.3, 3.4, 3.0, 17.8, -8, -2), (10.0, -0.2, 3.2, 3.6, 14.2, 12, -4), (13.6, 0.8, 2.2, 2.6, 7.6, 20, -5), (-13.0, -0.6, 2.2, 2.4, 6.4, -12, 5)), 161)
    q = moved(p, *(0.7 * noise(p, 4.0, seed, 2) for seed in (181, 182, 183)))
    hole = ball(moved(q, 0.8, 1.5, 0), (5.6, 9.6, 40.0)) + 0.4 * strata(p, 1.6, 184)
    return within(d, -hole, 0.4)


# -- Ice, with the rock that it hangs from (#419): the two are made apart, each with its own look --------------

def _icicles(p, hanging):
    """Of each where it hangs, x, y and z, how long it is and how thick at its root."""
    d = None
    for x, y, z, long, thick in hanging:
        down = np.clip((y - p[1]) / long, 0.0, 1.0)
        bend = 0.05 * thick * np.sin(5.0 * p[1] + 7.0 * x)
        one = np.hypot(p[0] - x - bend, p[2] - z) - thick * (1.0 - down) ** 0.75 * (1.0 + 0.16 * np.sin(17.0 * p[1] / (0.5 + thick) + 3.0 * x))
        one = 0.8 * np.maximum(np.maximum(one, y - long - p[1]), p[1] - y - 0.35)
        d = one if d is None else both(d, one, 0.07)
    return d


def _fluted(p, seed, much):
    """Bumps that run down, as water does that froze on its way."""
    return much * noise(p, (0.55, 5.0, 0.55), seed, 3) + 0.45 * much * noise(p, (0.17, 1.6, 0.17), seed + 1, 2)


def ice_fall_rock(p):
    q = moved(p, *(0.5 * noise(p, 3.2, seed, 2) for seed in (201, 202, 203)))
    d = broken(moved(q, -4.7, 1.4, -2.0), (3.0, 6.4, 3.5), 14, 204, 0.12, 0.8)
    d = both(d, broken(moved(q, 4.6, 1.0, -2.2), (3.0, 6.0, 3.4), 14, 205, 0.12, 0.8), 0.15)
    d = both(d, block(moved(q, 0, 2.1, -3.6), (3.6, 3.7, 2.3), 0.5), 0.5)
    d = both(d, broken(moved(q, -5.4, 0.1, 0.0), (1.9, 2.3, 1.7), 12, 206, 0.12, 0.8), 0.1)
    d = both(d, broken(moved(q, 5.5, 0.0, -0.9), (2.2, 2.9, 2.0), 13, 207, 0.12, 0.8), 0.1)
    for i, level in enumerate((1.4, 3.1, 4.7)):
        d = joint(d, p, (0.1 * (-1) ** i, 1, 0.08), level, 0.05, 0.5, 208 + i, 0.4)
    return weathered(d, p, 211, (0.14, 1.4), (0.03, 0.26))


def ice_fall(p):
    x, y, z = p
    # Over the lip, down the face in two steps, and out in a mound at its foot.
    face = -0.6 + 0.75 * smooth((3.4 - y) / 0.9) + 1.5 * smooth((1.1 - y) / 1.9) - 2.6 * smooth((y - 5.5) / 1.2)
    wide = 2.1 + 0.55 * smooth((3.0 - y) / 2.0) + 1.0 * smooth((0.9 - y) / 1.4) + 0.35 * noise((x * 0.0, y, z * 0.0), 1.3, 221, 2)
    front = z - face - 0.5 * noise(p, (1.7, 5.0, 1.7), 222, 2)
    d = within(front, np.abs(x + 0.3 * np.sin(0.8 * y)) - wide, 0.55)
    d = within(d, y - 6.1 - 0.2 * noise(p, 1.5, 223, 2), 0.3)
    d = np.maximum(d, -3.2 - z)
    d = 0.8 * (d + _fluted(p, 224, 0.42))
    chance = np.random.default_rng(225)
    hanging = [(at + chance.uniform(-0.12, 0.12), 3.5 + chance.uniform(-0.3, 0.2), -0.3 + chance.uniform(-0.15, 0.2), chance.uniform(0.7, 2.6), chance.uniform(0.1, 0.22)) for at in np.linspace(-2.1, 2.1, 13)]
    return weathered(both(d, _icicles(p, hanging), 0.3), p, 226, (0.0, 1.0), (0.012, 0.16))


LIP = 3.35  # metres: how high the roof is that the ice hangs from


def ice_ledge_rock(p):
    q = moved(p, *(0.45 * noise(p, 2.8, seed, 2) for seed in (231, 232, 233)))
    d = block(moved(q, 0, 1.6, -3.2), (4.9, 3.6, 1.6), 0.5)
    d = both(d, broken(moved(q, -0.4, LIP + 1.35, -0.9), (6.0, 1.75, 3.9), 15, 234, 0.12, 0.8), 0.45)
    d = both(d, broken(moved(q, -4.9, 0.6, -1.9), (1.7, 3.4, 2.3), 12, 235, 0.14, 0.8), 0.3)
    d = both(d, broken(moved(q, 4.7, 0.3, -2.3), (1.9, 3.0, 2.0), 13, 236, 0.14, 0.8), 0.3)
    # Level below, so that one can stand under all of it.
    d = np.maximum(d, -np.maximum(np.maximum(np.abs(p[0]) - 3.3, p[1] - LIP - 0.25 * noise(p, 1.6, 237, 2)), -1.9 - p[2]))
    for i, level in enumerate((LIP + 0.75, LIP + 1.7)):
        d = joint(d, p, (0.08 * (-1) ** i, 1, 0.05), level, 0.045, 0.5, 238 + i, 0.3)
    return weathered(d, p, 241, (0.1, 1.2), (0.028, 0.24))




def ice_ledge(p):
    chance = np.random.default_rng(244)
    hanging = []
    for at in np.linspace(-3.6, 3.4, 27):
        # Long at the sides and short in the middle, where one walks in.
        long = chance.uniform(0.35, 1.0) + 1.5 * chance.random() * abs(at / 3.6) ** 1.5
        hanging.append((at + chance.uniform(-0.1, 0.1), LIP + 0.3, 1.45 + 0.35 * np.cos(0.8 * at) + chance.uniform(-0.3, 0.2), long + 0.2, chance.uniform(0.07, 0.15) + 0.03 * long))
    hanging += [(chance.uniform(-3.0, 3.0), LIP + 0.25, chance.uniform(-1.4, 0.9), chance.uniform(0.3, 0.75), chance.uniform(0.05, 0.1)) for _ in range(14)]
    d = _icicles(p, hanging)
    # Two pillars that grew together, and what stands below the longest.
    for x, z, thick in ((-2.95, 1.25, 0.34), (-2.35, 1.5, 0.2), (3.0, 0.95, 0.3)):
        level = np.clip((p[1] - 0.2) / LIP, 0.0, 1.0)
        one = np.hypot(p[0] - x - 0.05 * np.sin(3.0 * p[1]), p[2] - z) - thick * (0.62 + 1.6 * (level - 0.5) ** 2 + 0.3 * (1.0 - level) ** 3)
        d = both(d, 0.8 * np.maximum(one, p[1] - LIP - 0.4), 0.16)
    for x, z, high, thick in ((-1.95, 1.75, 0.5, 0.22), (2.45, 1.5, 0.75, 0.24), (2.0, 1.75, 0.35, 0.2)):
        d = both(d, 0.8 * (np.hypot(p[0] - x, p[2] - z) - thick * np.clip(1.0 - p[1] / high, 0.0, 1.6) ** 0.6 * (p[1] < high)), 0.12)
    # What ran down the wall at the back.
    sheet = within(p[2] + 1.45 + 0.35 * noise(p, (0.9, 4.0, 0.9), 246, 2), np.abs(p[0] + 0.8) - 1.5 - 0.3 * np.sin(1.3 * p[1]), 0.3)
    d = both(d, 0.8 * np.maximum(np.maximum(sheet, p[1] - LIP - 0.2), -2.6 - p[2]), 0.15)
    return weathered(d + _fluted(p, 247, 0.05), p, 248, (0.0, 1.0), (0.008, 0.14))


def _shard(p, x, z, radii, turn, tilt, seed):
    q = turned(moved(p, x, 0.0, z), turn, tilt, 0)
    q = (q[0] * (1 + 0.16 * np.maximum(q[1], 0) / radii[1] * 2.2), q[1], q[2] * (1 + 0.16 * np.maximum(q[1], 0) / radii[1] * 2.2))
    return broken(q, radii, 13, seed, 0.03, 0.74)


def ice_spires(p):
    d = None
    for i, (x, z, wide, high, deep, turn, tilt) in enumerate(((0, 0, 0.95, 5.6, 0.8, 10, 5), (1.3, 0.5, 0.75, 3.9, 0.65, 50, -13), (-1.2, 0.35, 0.75, 4.4, 0.6, -20, 15), (0.35, -1.15, 0.7, 3.2, 0.6, 80, -9),
                                                              (-0.5, 1.25, 0.6, 2.5, 0.55, 30, 12), (2.2, -0.5, 0.5, 2.0, 0.5, 15, -22), (-2.1, -0.6, 0.55, 2.3, 0.5, -50, 24), (1.2, 1.7, 0.45, 1.4, 0.45, 70, -16))):
        one = _shard(p, x, z, (wide, high, deep), turn, tilt, 251 + i)
        d = one if d is None else both(d, one, 0.05)
    return 0.8 * weathered(d, p, 261, (0.05, 1.2), (0.012, 0.2))


def ice_block_a(p):
    q = moved(p, *(0.22 * noise(p, 2.0, seed, 2) for seed in (271, 272, 273)))
    d = broken(turned(moved(q, 0, 0.9, 0), 12, 9, 4), (2.1, 2.5, 1.8), 11, 274, 0.04, 0.76)
    d = both(d, broken(turned(moved(q, 2.1, 0.2, 0.7), 40, -14, 0), (1.3, 1.45, 1.2), 11, 275, 0.04, 0.78), 0.04)
    d = joint(d, p, (0.4, 1, 0.1), 1.35, 0.035, 0.35, 276)
    return weathered(d, p, 277, (0.06, 1.1), (0.016, 0.2))


def ice_block_b(p):
    q = moved(p, *(0.1 * noise(p, 1.0, seed, 2) for seed in (281, 282, 283)))
    d = broken(turned(moved(q, 0, 0.3, 0), 20, 16, -7), (1.0, 0.85, 0.8), 14, 288, 0.035, 0.76)
    return weathered(d, p, 285, (0.03, 0.7), (0.008, 0.12))


# Of each shape: what it is; from where to where it reaches, in metres; and how fine it is looked at. Its faces are up to generate_rocks.gd.
# -- The Ochre Waste (#415) --------------------------------------------------------

def _spires(p, columns, seed):
    """Towers of earth that termites heaped up, grown together: of each where it stands, x and z, how high it is, how wide at its foot, and how far its top leans."""
    x, y, z = p
    d = None
    for i, (cx, cz, high, wide, lean_x, lean_z) in enumerate(columns):
        t = np.clip(y / high, -0.3, 1.2)
        # Flutes that run down it, and lumps where they built last.
        dx, dz = x - cx - lean_x * t * t, z - cz - lean_z * t * t
        turn = np.arctan2(dz, dx)
        reach = wide * (0.16 + 0.84 * np.clip(1.0 - t, 0.0, 1.4) ** 0.72)
        reach = reach * (1.0 + 0.13 * np.sin(5.0 * turn + 1.7 * i + 1.2 * np.sin(2.3 * y)) + 0.06 * np.sin(9.0 * turn + 3.1 * i))
        one = np.maximum((np.hypot(dx, dz) - reach) * 0.8, y - high + 0.5 * np.hypot(dx, dz))
        d = one if d is None else both(d, one, 0.28)
    d = d + 0.10 * noise(p, (0.75, 0.55, 0.75), seed, 3) + 0.035 * noise(p, 0.17, seed + 9, 2)
    # The slope of what the rain washed down from it, which goes on into the ground, so that it has no edge.
    apron = max(1.9 * max(column[3] for column in columns), 1.0)
    out = np.hypot(x, z) / apron
    top = np.where(out < 1.0, 0.34 * np.clip(1.0 - out, 0.0, 1.0) ** 1.4, -1.1 * apron * (out - 1.0)) - 0.05 + 0.05 * noise(p, 0.6, seed + 5, 2)
    return both(d, np.maximum((y - top) * 0.65, -0.55 * apron - y), 0.22)


def mound_a(p):
    return _spires(p, ((0, 0, 3.7, 0.95, 0.35, -0.1), (0.75, 0.35, 2.4, 0.7, 0.35, 0.2), (-0.7, 0.3, 1.9, 0.62, -0.3, 0.15), (0.1, -0.75, 1.5, 0.6, 0.0, -0.25)), 71)


def mound_b(p):
    return _spires(p, ((0, 0, 1.45, 0.62, -0.12, 0.1), (0.5, -0.15, 0.85, 0.42, 0.1, -0.1)), 72)


def mound_c(p):
    """A wall of spires, as high as a house."""
    return _spires(p, ((0.2, 0, 6.3, 1.25, 0.3, 0.2), (1.4, 0.2, 5.0, 1.0, 0.5, -0.1), (-1.15, -0.1, 5.3, 1.1, -0.35, 0.1), (-2.2, 0.15, 3.4, 0.85, -0.5, 0.1), (2.4, 0.0, 3.0, 0.8, 0.45, 0.1),
                       (0.4, 0.95, 2.6, 0.8, 0.1, 0.4), (-0.6, -0.95, 2.9, 0.85, 0.0, -0.35)), 73)


def _limb(p, points):
    """A bone or a horn along [points], of each x, y, z and how thick it is there."""
    d = None
    for (ax, ay, az, a), (bx, by, bz, b) in zip(points, points[1:]):
        wx, wy, wz = bx - ax, by - ay, bz - az
        along = np.clip(((p[0] - ax) * wx + (p[1] - ay) * wy + (p[2] - az) * wz) / (wx * wx + wy * wy + wz * wz), 0.0, 1.0)
        one = np.sqrt((p[0] - ax - along * wx) ** 2 + (p[1] - ay - along * wy) ** 2 + (p[2] - az - along * wz) ** 2) - (a + along * (b - a))
        d = one if d is None else np.minimum(d, one)
    return d


def bone_skull(p):
    """The skull of something with horns, its jaw in the sand."""
    x, y, z = p
    side = (x, y, np.abs(z))
    d = ball(moved(side, -0.05, 0.33, 0.0), (0.36, 0.27, 0.27))
    wide = np.interp(x, (0.0, 0.35, 0.75, 1.0), (0.24, 0.17, 0.12, 0.13))
    high = np.interp(x, (0.0, 0.35, 0.75, 1.0), (0.52, 0.42, 0.28, 0.22))
    snout = within(np.maximum(np.abs(z) - wide, np.abs(y - 0.5 * high + 0.03) - 0.5 * high - 0.03), np.maximum(x - 1.02, -x), 0.1)
    d = both(d, snout, 0.09)
    d = both(d, _limb(side, ((-0.02, 0.38, 0.22, 0.075), (0.28, 0.34, 0.24, 0.05), (0.5, 0.2, 0.15, 0.05))), 0.05)
    d = np.maximum(d, -ball(moved(side, 0.24, 0.41, 0.235), (0.115, 0.095, 0.12)))
    d = np.maximum(d, -ball(moved(side, 0.92, 0.23, 0.05), (0.15, 0.07, 0.045)))
    d = np.maximum(d, -ball(moved(side, -0.22, 0.2, 0.27), (0.13, 0.12, 0.1)))
    # A line of teeth, and the seams of the bone.
    d = d + 0.012 * np.clip(1.0 - np.abs(y - 0.03) / 0.06, 0, 1) * np.sin(x * 62.0) * (x > 0.3) + 0.012 * noise(p, 0.16, 81, 3)
    horn = _limb(side, ((-0.12, 0.47, 0.15, 0.085), (-0.24, 0.62, 0.36, 0.075), (-0.27, 0.83, 0.56, 0.06), (-0.16, 1.08, 0.66, 0.042), (0.03, 1.27, 0.64, 0.022), (0.17, 1.35, 0.58, 0.008)))
    return both(d, horn + 0.006 * np.sin(38.0 * (y + 0.6 * np.abs(z))), 0.035)


def bone_ribs(p):
    """The back and the ribs of something as long as a barn, under which one walks through."""
    x, y, z = p
    back = _limb(p, tuple((at, high, 0.12 * np.sin(at * 0.5), thick) for at, high, thick in
                          ((-7.4, -0.5, 0.05), (-6.2, 0.55, 0.09), (-4.8, 1.65, 0.13), (-3.2, 2.7, 0.17), (-1.4, 3.35, 0.2), (0.6, 3.5, 0.21), (2.4, 3.2, 0.2), (4.0, 2.45, 0.18), (5.2, 1.4, 0.15), (6.0, 0.1, 0.12))))
    along = np.interp(x, (-7.4, -4.8, -1.4, 2.4, 5.2, 6.0), (0.0, 2.9, 6.6, 10.4, 13.6, 15.0))
    # Each bone of it has a thicker end, and a spur above.
    d = back - 0.07 * np.clip(np.cos(2.0 * np.pi * along / 0.62), -0.4, 1.0)
    level = np.interp(x, (-7.4, -6.2, -4.8, -3.2, -1.4, 0.6, 2.4, 4.0, 5.2, 6.0), (-0.5, 0.55, 1.65, 2.7, 3.35, 3.5, 3.2, 2.45, 1.4, 0.1))
    spur = np.maximum(np.maximum(np.abs(z - 0.12 * np.sin(x * 0.5)) - 0.045, np.abs((along + 0.31) % 0.62 - 0.31) - 0.10), np.maximum(level - y, y - level - 0.16 - 0.4 * np.clip(level / 3.5, 0, 1)))
    d = both(d, spur, 0.09)
    # Rib by rib: where it is along x, half how wide it stands, how much of it is left on each side, and how it leans.
    for at, wide, left, right, lean in ((-4.4, 1.15, 1.0, 0.6, -0.4), (-3.5, 1.5, 1.0, 1.0, -0.3), (-2.6, 1.75, 1.0, 1.0, -0.2), (-1.65, 1.95, 0.45, 1.0, -0.1), (-0.7, 2.05, 1.0, 1.0, 0.0), (0.25, 2.1, 1.0, 1.0, 0.1),
                                        (1.2, 2.0, 1.0, 0.35, 0.15), (2.1, 1.85, 1.0, 1.0, 0.25), (3.0, 1.6, 0.7, 1.0, 0.35), (3.85, 1.3, 1.0, 1.0, 0.45)):
        top = float(np.interp(at, (-4.8, -3.2, -1.4, 0.6, 2.4, 4.0), (1.65, 2.7, 3.35, 3.5, 3.2, 2.45)))
        for sided, share in ((-1.0, left), (1.0, right)):
            points = []
            for t in np.linspace(0.0, 1.0, 11):
                # Out from the back, round, and in again where it goes into the sand.
                turn = np.pi * (0.5 - 0.72 * t * share)
                points.append((at + lean * t * share, top - 0.05 + (np.sin(turn) - 1.0) * (0.72 * top), sided * wide * np.cos(turn), 0.115 - 0.045 * t))
            points = [(px, py, pz + 0.12 * np.sin(at * 0.5), r) for px, py, pz, r in points]
            d = both(d, _limb(p, points), 0.07)
    return d + 0.018 * noise(p, 0.4, 82, 3)


SHAPES = {
    "granite_tor": (granite_tor, ((-3.6, -1.3, -3.0), (4.4, 6.4, 3.0)), 0.06),
    "granite_split": (granite_split, ((-3.6, -1.1, -2.6), (4.2, 3.9, 2.6)), 0.05),
    "granite_house": (granite_house, ((-5.6, -2.4, -5.0), (5.6, 6.8, 5.0)), 0.08),
    "granite_spire": (granite_spire, ((-3.6, -1.6, -3.4), (4.0, 11.2, 3.6)), 0.075),
    "granite_balance": (granite_balance, ((-4.8, -2.0, -4.0), (4.8, 9.4, 4.0)), 0.08),
    "granite_arch": (granite_arch, ((-16.5, -3.0, -6.5), (16.5, 14.0, 6.5)), 0.13),
    "slate_plate_a": (slate_plate_a, ((-1.3, -0.4, -1.1), (1.3, 0.45, 1.1)), 0.018),
    "slate_plate_b": (slate_plate_b, ((-1.4, -0.45, -1.4), (1.5, 0.55, 1.4)), 0.02),
    "slate_stone": (slate_stone, ((-0.8, -0.35, -0.7), (0.8, 0.75, 0.7)), 0.014),
    "slate_upright_a": (slate_upright_a, ((-1.5, -1.0, -1.3), (1.5, 2.5, 1.3)), 0.025),
    "slate_upright_b": (slate_upright_b, ((-2.4, -1.2, -1.9), (2.4, 3.1, 1.9)), 0.032),
    "slate_rib": (slate_rib, ((-6.2, -1.6, -5.6), (6.2, 4.6, 5.6)), 0.07),
    "slate_needle": (slate_needle, ((-6.0, -2.4, -4.6), (6.4, 17.6, 4.6)), 0.1),
    "iron_block": (iron_block, ((-1.6, -0.6, -1.4), (1.6, 1.7, 1.4)), 0.025),
    "iron_ledge": (iron_ledge, ((-5.0, -1.5, -3.8), (5.0, 3.0, 3.8)), 0.06),
    "iron_butte": (iron_butte, ((-5.2, -2.0, -4.6), (5.2, 9.6, 4.6)), 0.08),
    "iron_arch": (iron_arch, ((-13.4, -2.6, -5.0), (13.4, 12.6, 5.0)), 0.12),
    "sand_hoodoo_a": (sand_hoodoo_a, ((-3.8, -1.6, -3.8), (3.8, 7.6, 3.8)), 0.05),
    "sand_hoodoo_b": (sand_hoodoo_b, ((-4.8, -1.5, -3.4), (5.0, 6.3, 4.2)), 0.05),
    "sand_mushroom": (sand_mushroom, ((-3.7, -1.0, -3.7), (3.7, 4.2, 3.7)), 0.045),
    "sand_yardang": (sand_yardang, ((-7.0, -1.2, -2.8), (7.0, 4.2, 2.8)), 0.06),
    "sand_dome": (sand_dome, ((-9.6, -1.9, -7.4), (10.2, 4.8, 7.0)), 0.09),
    "sand_slab": (sand_slab, ((-1.2, -0.3, -1.0), (1.2, 0.4, 1.0)), 0.018),
    "sand_arch": (sand_arch, ((-27.0, -4.0, -10.5), (26.5, 16.6, 10.5)), 0.16),
    "sand_balance": (sand_balance, ((-7.4, -2.5, -7.4), (7.4, 10.8, 7.4)), 0.085),
    "coast_round_a": (coast_round_a, ((-1.6, -0.6, -1.4), (1.6, 1.6, 1.4)), 0.028),
    "coast_round_b": (coast_round_b, ((-1.5, -0.6, -1.2), (1.5, 1.2, 1.2)), 0.026),
    "coast_ledge": (coast_ledge, ((-5.6, -1.9, -4.2), (6.4, 2.9, 4.6)), 0.06),
    "coast_stack_a": (coast_stack_a, ((-5.6, -5.0, -5.2), (6.2, 14.6, 5.0)), 0.11),
    "coast_stack_b": (coast_stack_b, ((-8.6, -7.0, -7.4), (9.6, 25.0, 6.6)), 0.16),
    "coast_arch": (coast_arch, ((-18.0, -7.0, -7.0), (18.0, 20.0, 7.0)), 0.17),
    "ice_fall_rock": (ice_fall_rock, ((-8.2, -1.6, -6.2), (8.2, 8.6, 2.4)), 0.085),
    "ice_fall": (ice_fall, ((-5.2, -1.6, -3.4), (5.2, 6.2, 3.0)), 0.05),
    "ice_ledge_rock": (ice_ledge_rock, ((-7.0, -1.6, -5.4), (6.8, 6.6, 3.4)), 0.075),
    "ice_ledge": (ice_ledge, ((-4.4, -1.6, -2.7), (4.3, 3.75, 2.4)), 0.036),
    "ice_spires": (ice_spires, ((-3.8, -1.0, -2.6), (3.8, 5.6, 2.9)), 0.05),
    "ice_block_a": (ice_block_a, ((-2.8, -1.2, -2.4), (3.8, 3.7, 2.4)), 0.045),
    "ice_block_b": (ice_block_b, ((-2.4, -0.7, -2.2), (2.4, 1.6, 2.2)), 0.034),
    "mound_a": (mound_a, ((-3.0, -0.8, -3.0), (3.0, 4.0, 3.0)), 0.045),
    "mound_b": (mound_b, ((-1.9, -0.6, -1.9), (1.9, 1.8, 1.9)), 0.028),
    "mound_c": (mound_c, ((-4.4, -1.2, -3.9), (4.4, 6.8, 3.9)), 0.075),
    "bone_skull": (bone_skull, ((-0.7, -0.25, -0.85), (1.2, 1.5, 0.85)), 0.0125),
    "bone_ribs": (bone_ribs, ((-7.6, -1.0, -2.7), (6.4, 4.6, 2.7)), 0.04),
}

# Those that hang from the rock of another shape.
HANGS = ("ice_fall", "ice_ledge")


# -- The surface of a solid ------------------------------------------------------

def surface(d, corner, cell):
    """The corners and the faces, three numbers each, of where [d] is 0: a corner in each cell that has some of it, and four of those round each step from outside to inside."""
    inside = d < 0.0
    shape = np.array(d.shape) - 1
    total, count = np.zeros((*shape, 3)), np.zeros(shape, np.int32)
    for axis in range(3):
        one = np.moveaxis(d, axis, 0)
        a, b = one[:-1], one[1:]
        crosses = (a < 0.0) != (b < 0.0)
        with np.errstate(divide="ignore", invalid="ignore"):
            part = np.where(crosses, a / (a - b), 0.0)
        others = [other for other in range(3) if other != axis]
        for i in range(2):
            for j in range(2):
                here = np.s_[:, i:i + shape[others[0]], j:j + shape[others[1]]]
                found = np.moveaxis(crosses[here], 0, axis)
                count += found
                total[..., axis] += np.moveaxis(part[here], 0, axis)
                total[..., others[0]] += i * found
                total[..., others[1]] += j * found
    has = count > 0
    numbers = np.full(shape, -1, np.int64)
    numbers[has] = np.arange(int(has.sum()))
    corners = (np.argwhere(has) + total[has] / count[has][:, None]) * cell + corner
    faces = []
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        one = np.moveaxis(inside, (axis, u, v), (0, 1, 2))
        cells = np.moveaxis(numbers, (axis, u, v), (0, 1, 2))
        enters = one[:-1, 1:-1, 1:-1] != one[1:, 1:-1, 1:-1]
        at = np.argwhere(enters)
        out = one[:-1, 1:-1, 1:-1][enters]
        four = [cells[at[:, 0], at[:, 1] + i, at[:, 2] + j] for i, j in ((0, 0), (1, 0), (1, 1), (0, 1))]
        # Godot's front faces go round with the clock.
        four = np.where(out[:, None], np.column_stack(four[::-1]), np.column_stack(four))
        faces += [four[:, [0, 1, 2]], four[:, [0, 2, 3]]]
    return corners, np.concatenate(faces)


def make(name):
    """The corners of a shape, their normals, how much sky each sees and how much it is an edge, and its faces."""
    what, (low, high), cell = SHAPES[name]
    corner = np.array(low, np.float64)
    count = np.ceil((np.array(high) - corner) / cell).astype(int) + 1
    p = np.meshgrid(*(corner[i] + cell * np.arange(count[i]) for i in range(3)), indexing="ij")
    d = what([axis.astype(np.float64) for axis in p]).astype(np.float64)
    # Only what hangs together; what hangs from another shape is in more pieces.
    parts, many = ndimage.label(d < 0.0)
    if many > 1 and name not in HANGS:
        largest = np.argmax(ndimage.sum_labels(np.ones(d.shape), parts, np.arange(1, many + 1))) + 1
        d = np.where((parts > 0) & (parts != largest), 0.5 * cell, d)
    # Closed at the sides, and open below, where it is in the ground.
    for face in (np.s_[0], np.s_[-1], np.s_[:, -1], np.s_[:, :, 0], np.s_[:, :, -1]):
        d[face] = np.maximum(d[face], 0.5 * cell)
    corners, faces = surface(d, corner, cell)
    at = ((corners - corner) / cell).T
    slope = np.stack([ndimage.map_coordinates(axis, at, order=1, mode="nearest") for axis in np.gradient(ndimage.gaussian_filter(d, 0.7), cell)], 1)
    normal = slope / np.maximum(np.linalg.norm(slope, axis=1, keepdims=True), 1e-9)
    # What is above it, up to so far as it is large, takes the sky.
    size = 0.12 * float(np.max(np.array(high) - corner))
    hidden = np.zeros(len(corners))
    for far, much in ((0.12, 0.35), (0.35, 0.35), (1.0, 0.3)):
        away = far * size
        outside = ndimage.map_coordinates(d, ((corners + normal * away - corner) / cell).T, order=1, mode="nearest")
        hidden += much * np.clip(1.0 - outside / away, 0.0, 1.0)
    away = 0.1 * size
    within_ = ndimage.map_coordinates(d, ((corners - normal * away - corner) / cell).T, order=1, mode="nearest")
    edge = np.clip(1.0 + within_ / away, 0.0, 1.0)
    return corners, normal, np.column_stack([np.clip(1.0 - hidden, 0.0, 1.0), edge]), faces


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the shapes of the rocks for which there is no scan.")
    parser.add_argument("--only", action="append", choices=list(SHAPES), help="one of them, anew (repeatable)")
    parser.add_argument("--all", action="store_true", help="all of them, anew")
    args = parser.parse_args()
    os.makedirs(CACHE, exist_ok=True)
    for name in args.only or SHAPES:
        path = os.path.join(CACHE, f"{name}.shape")
        if os.path.exists(path) and not args.all and not args.only:
            continue
        start = time.perf_counter()
        corners, normal, looks, faces = make(name)
        with open(path + ".part", "wb") as f:
            f.write(np.array([len(corners), len(faces)], "<i4").tobytes())
            for values, kind in ((corners, "<f4"), (normal, "<f4"), (looks, "<f4"), (faces, "<i4")):
                f.write(values.astype(kind).tobytes())
        os.replace(path + ".part", path)
        print(f"{PROG}: {name}, {len(faces)} faces, from {np.round(corners.min(0), 2)} to {np.round(corners.max(0), 2)}, {time.perf_counter() - start:.1f} s", flush=True)


if __name__ == "__main__":
    main()

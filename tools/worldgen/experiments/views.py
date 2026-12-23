"""Pictures of the ground for the comparison (compare.py, #246): from above,
its slope, and a view across it from near the ground."""

import numpy as np
from numba import njit, prange
from PIL import Image
from scipy import ndimage

import ground
import render
import terrain

# Where each crop is looked at from: [x, z], the point looked at, the height
# of the eye above the ground, in metres, and where the sun is.
CAMERAS = {
    "mountains": ((-300.0, -3740.0), (-760.0, -4900.0), 6.0, (-0.75, 0.55, 0.36)),
    "lowlands": ((-930.0, 60.0), (-760.0, -1100.0), 6.0, (-0.55, 0.50, -0.67)),
}
VIEW = (1280, 720)
FIELD = 62.0  # degrees across
GRASS, ROCK, SAND, SNOW = (118, 138, 78), (128, 120, 112), (206, 176, 120), (238, 240, 244)
WATER = (70, 116, 146)
SUN = np.array([-0.55, 0.50, -0.67])  # on the maps: from the north-west, a little low


def _light(height, pixel, stretch=1.0):
    south, east = np.gradient(height * stretch, pixel)
    light = (-SUN[0] * east + SUN[1] - SUN[2] * south) / np.sqrt(east ** 2 + south ** 2 + 1.0) / np.linalg.norm(SUN)
    return np.clip(0.5 + 0.5 * light / (SUN[1] / np.linalg.norm(SUN)), 0.3, 1.45)[..., None]


def water_level(world, height, area):
    """The level of the water that belongs at each pixel of the ground
    [height], by the coarse map: of its lake, or of a river within 15 m; minus
    infinity elsewhere. A river that has cut its bed lower than the map says
    runs in that bed, but ground more than 12 m lower is not its bed."""
    level = np.where(ground.sample(world.land, ground.whole(ground.COARSE), area, 1) > 0.5, -np.inf, world.sea_level)
    for number, height in world.lake_levels.items():
        level[ground.sample(world.water == number, ground.whole(ground.COARSE), area, 1) > 0.5] = height
    distance, river = ground.river_field(world, area, 15.0)
    here = np.isfinite(distance) & ~np.isfinite(level) & (height > river - 12.0)
    river = np.where(height > river - 2.0, river, np.where(distance <= ground.RIVER_HALF_WIDTH, height + 1.0, -np.inf))
    return np.where(here, river, level).astype(np.float32)


def whole_map(world, height, streams, reference):
    """Relief, with the streams the water really makes in dark blue, and the
    rivers of the coarse map in red."""
    land = height > world.sea_level
    colours = np.where(land[..., None], render._ramp(height, render.LAND_COLOURS) * _light(height, ground.WHOLE_PIXEL, 1.4),
                       render._ramp(np.minimum(height, 0.0), render.SEA_COLOURS))
    colours[ndimage.binary_dilation(streams, iterations=2)] = (24, 70, 150)
    colours[reference["river"] & ~streams] = (200, 40, 30)
    lakes = reference["water"] > 0
    colours[lakes ^ ndimage.binary_erosion(lakes, iterations=2)] = (200, 40, 30)
    return Image.fromarray(np.clip(colours, 0, 255).astype(np.uint8))


def ground_colours(world, height, area):
    south, east = np.gradient(height, area.pixel)
    steep = np.hypot(south, east)
    rough = 60.0 * ground.noise.fractal(*area.grid(), world.seed, "snow_line", 500.0, 4)
    desert = ground.sample(world.biome == terrain.BIOME["desert"], ground.whole(ground.COARSE), area, 1)
    colours = np.where((desert > 0.5)[..., None], np.array(SAND, float), np.array(GRASS, float))
    rock = np.clip((steep - 0.65) / 0.25, 0, 1) + np.clip((height + rough - world.layout["rock_above"]) / 60, 0, 1)
    colours += np.clip(rock, 0, 1)[..., None] * (np.array(ROCK, float) - colours)
    snow = np.clip((height + rough - world.layout["snow_above"]) / 40, 0, 1) * np.clip((1.3 - steep) / 0.3, 0, 1)
    return colours + snow[..., None] * (np.array(SNOW, float) - colours)


def relief(world, height, area):
    colours = ground_colours(world, height, area) * _light(height, area.pixel)
    colours[height < water_level(world, height, area)] = WATER
    return Image.fromarray(np.clip(colours, 0, 255).astype(np.uint8))


def slope_map(degrees):
    """Green under 25 degrees, yellow to orange up to 45, red above."""
    stops = [(0, (236, 240, 226)), (24.9, (112, 160, 96)), (25, (246, 214, 110)), (44.9, (222, 128, 52)),
             (45, (178, 34, 38)), (75, (70, 8, 24))]
    return Image.fromarray(np.clip(render._ramp(degrees, stops), 0, 255).astype(np.uint8))


@njit(cache=True)
def _at(layer, x0, z0, pixel, x, z):
    n = layer.shape[0]
    c, r = min(max((x - x0) / pixel - 0.5, 0.0), n - 1.001), min(max((z - z0) / pixel - 0.5, 0.0), n - 1.001)
    i, j = int(r), int(c)
    u, v = c - j, r - i
    return ((layer[i, j] * (1 - u) + layer[i, j + 1] * u) * (1 - v) + (layer[i + 1, j] * (1 - u) + layer[i + 1, j + 1] * u) * v)


@njit(cache=True)
def _surface(near, far, nbox, fbox, x, z):
    if nbox[0] + 2 < x < nbox[0] + nbox[2] - 2 and nbox[1] + 2 < z < nbox[1] + nbox[2] - 2:
        return _at(near, nbox[0], nbox[1], nbox[3], x, z)
    return _at(far, fbox[0], fbox[1], fbox[3], x, z)


@njit(cache=True, parallel=True)
def _march(near, far, nbox, fbox, eye, forward, right, up, wide, size, sun, out_t, out_n, out_lit):
    width, height = size
    for row in prange(height):
        for column in range(width):
            a = (2.0 * (column + 0.5) / width - 1.0) * wide
            b = (1.0 - 2.0 * (row + 0.5) / height) * wide * height / width
            d = forward + a * right + b * up
            d = d / np.sqrt((d * d).sum())
            t, before, hit = 0.5, 0.0, False
            while t < 15000.0:
                gap = eye[1] + t * d[1] - _surface(near, far, nbox, fbox, eye[0] + t * d[0], eye[2] + t * d[2])
                if gap < 0.0:
                    hit = True
                    break
                before = t
                t += max(0.25 * gap, 0.0008 * t, 0.15)
                if eye[1] + t * d[1] > 1600.0 and d[1] > 0:
                    break
            if not hit:
                out_t[row, column] = np.inf
                continue
            for _ in range(12):
                middle = 0.5 * (before + t)
                if eye[1] + middle * d[1] < _surface(near, far, nbox, fbox, eye[0] + middle * d[0], eye[2] + middle * d[2]):
                    t = middle
                else:
                    before = middle
            out_t[row, column] = t
            x, z, e = eye[0] + t * d[0], eye[2] + t * d[2], max(0.7, 0.0012 * t)
            east = (_surface(near, far, nbox, fbox, x + e, z) - _surface(near, far, nbox, fbox, x - e, z)) / (2 * e)
            south = (_surface(near, far, nbox, fbox, x, z + e) - _surface(near, far, nbox, fbox, x, z - e)) / (2 * e)
            n = 1.0 / np.sqrt(east * east + south * south + 1.0)
            out_n[row, column, 0], out_n[row, column, 1], out_n[row, column, 2] = -east * n, n, -south * n
            y, s, lit = eye[1] + t * d[1] + 0.3 + 0.002 * t, 1.0 + 0.002 * t, 1.0
            while s < 2500.0:
                gap = y + s * sun[1] - _surface(near, far, nbox, fbox, x + s * sun[0], z + s * sun[2])
                if gap < 0.0:
                    lit = 0.0
                    break
                lit = min(lit, 0.3 + 25.0 * gap / s)
                s += max(0.4 * gap, 0.02 * s, 0.7)
            out_lit[row, column] = min(lit, 1.0)


def perspective(world, crop, area, whole, name):
    """What someone standing in the crop sees; beyond it, the rest of the
    world at 8 m a pixel."""
    (x, z), (to_x, to_z), above, sun = CAMERAS[name]
    far_area = ground.whole(ground.WHOLE_PIXEL)
    waters = [water_level(world, h, a) for h, a in ((crop, area), (whole, far_area))]
    near, far = (np.maximum(h, w).astype(np.float32) for h, w in zip((crop, whole), waters))
    boxes = [np.array([a.x0, a.z0, a.side, a.pixel]) for a in (area, far_area)]
    floor = _surface(near, far, *boxes, x, z)
    eye = np.array([x, floor + above, z])
    forward = np.array([to_x - x, _surface(near, far, *boxes, to_x, to_z) - eye[1], to_z - z])
    forward /= np.linalg.norm(forward)
    right = np.cross(forward, [0.0, 1.0, 0.0])
    right /= np.linalg.norm(right)
    up, (w, h) = np.cross(right, forward), VIEW
    t, normal, lit = np.empty((h, w)), np.zeros((h, w, 3)), np.zeros((h, w))
    sun = np.array(sun) / np.linalg.norm(sun)
    wide = np.tan(np.radians(FIELD / 2))
    _march(near, far, *boxes, eye, forward, right, up, wide, VIEW, sun, t, normal, lit)

    a = ((np.arange(w) + 0.5) / w * 2 - 1) * wide
    b = (1 - (np.arange(h) + 0.5) / h * 2) * wide * h / w
    rays = forward + a[None, :, None] * right + b[:, None, None] * up
    rays /= np.linalg.norm(rays, axis=-1, keepdims=True)
    sky = np.array([206, 218, 226.0]) + np.clip(rays[..., 1:2] * 2.2, 0, 1) * (np.array([112, 156, 204.0]) - np.array([206, 218, 226.0]))
    seen = np.isfinite(t)
    at = eye + rays * np.where(seen, t, 0.0)[..., None]
    picks = []
    for layer, a_ in ((crop, area), (whole, far_area)):
        colours = ground_colours(world, layer, a_)
        colours[layer < waters[len(picks)]] = WATER
        r = np.clip(((at[..., 2] - a_.z0) / a_.pixel).astype(int), 0, a_.count - 1)
        c = np.clip(((at[..., 0] - a_.x0) / a_.pixel).astype(int), 0, a_.count - 1)
        picks.append(colours[r, c])
    inside = (np.abs(at[..., 0] - area.x0 - area.side / 2) < area.side / 2 - 2) & (np.abs(at[..., 2] - area.z0 - area.side / 2) < area.side / 2 - 2)
    colours = np.where(inside[..., None], *picks)
    direct = np.clip((normal * sun).sum(-1), 0, 1) * lit
    shade = direct[..., None] * np.array([1.25, 1.18, 1.0]) + (0.32 + 0.14 * normal[..., 1:2]) * np.array([0.85, 0.95, 1.1])
    haze = 1 - np.exp(-np.where(seen, t, 0.0) / 9000.0)[..., None]
    colours = colours * shade * (1 - haze) + np.array([190, 206, 220.0]) * haze
    return Image.fromarray(np.clip(np.where(seen[..., None], colours, sky), 0, 255).astype(np.uint8))

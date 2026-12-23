"""The world of the Terrain3D trial (#247), as raw files that import_world.gd
turns into Terrain3D's own: the coarse map of data/world/layout.json, made
finer with fractal noise, and the ground textures.

It writes, for each region that is not all deep sea, <out>/<x>_<z>.raw: the
heights (32-bit floats), the control map (32-bit integers in Terrain3D's
format) and the colour map (RGBA, 8 bits), one after another. Vertex [i] of
region [x] is at (x * size + i) * spacing metres. trial.py calls it.
"""

import json
import multiprocessing
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.realpath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "tools", "worldgen"))

import layout as layouts  # noqa: E402
import noise  # noqa: E402
import terrain  # noqa: E402

COARSE = 16.0
WORLD = 16384
DEEP = -40.0  # metres: a region that lies wholly below this is left out
TEXTURES = ["grass", "dry_grass", "rock", "sand", "snow", "forest_floor"]
TEXTURE_OF = {"sea": "sand", "lake": "sand", "grassland": "grass", "plains": "dry_grass", "heath": "dry_grass",
              "forest": "forest_floor", "desert": "sand", "rock": "rock", "snow": "snow"}
TEXTURE_SIDE = 1024

_coarse = {}  # the coarse layers, shared with the worker processes


def load_coarse():
    world = terrain.World(layouts.load(os.path.join(REPO, "data", "world", "layout.json")), COARSE)
    slope = np.hypot(*np.gradient(world.height, COARSE))
    kernel = np.exp(-0.5 * (np.arange(-18, 19) / 6.0) ** 2)
    kernel /= kernel.sum()
    slope = np.where(world.land, slope, 0.0)
    for axis in (0, 1):
        slope = np.apply_along_axis(np.convolve, axis, slope, kernel, "same")
    _coarse.update(
        height=world.height.astype(np.float32), biome=world.biome, seed=world.seed,
        # As the noise of the terrain-detail experiment: rougher where it is steep.
        roughness=np.clip(0.012 + 0.16 * slope, 0.0, 0.1).astype(np.float32),
        texture=np.array([TEXTURES.index(TEXTURE_OF[name]) for name in terrain.BIOMES], np.uint32))


def _weights(at, count):
    """(the four pixels round each position, their Catmull-Rom weights)."""
    cell = np.floor(at).astype(np.int64)
    t = at - cell
    weights = np.stack([((2 - t) * t - 1) * t, (3 * t - 5) * t * t + 2, ((4 - 3 * t) * t + 1) * t, (t - 1) * t * t]) / 2
    return np.clip(np.stack([cell - 1, cell, cell + 1, cell + 2]), 0, count - 1), weights


def sample(layer, x, z):
    """[layer] at the grid of the axes [x] and [z], in metres."""
    rows, row_weights = _weights((z + WORLD / 2) / COARSE - 0.5, layer.shape[0])
    columns, column_weights = _weights((x + WORLD / 2) / COARSE - 0.5, layer.shape[1])
    low, high = columns.min(), columns.max() + 1
    lines = sum(layer[rows[i], low:high] * row_weights[i][:, None] for i in range(4))
    return sum(lines[:, columns[i] - low] * column_weights[i] for i in range(4))


def heights(x, z, spacing):
    grid_x, grid_z = np.meshgrid(x, z)
    detail, wavelength = np.zeros_like(grid_x), 32.0
    while wavelength >= 2 * spacing:
        detail += wavelength * noise.fractal(grid_x, grid_z, _coarse["seed"], f"fine_{wavelength:g}", wavelength, 1)
        wavelength /= 2
    return sample(_coarse["height"], x, z) + detail * sample(_coarse["roughness"], x, z)


def region(job):
    """Makes one region; returns whether it was kept."""
    rx, rz, size, spacing, out = job
    # One vertex more on every side, for the slopes.
    x = (rx * size + np.arange(-1.0, size + 1)) * spacing
    z = (rz * size + np.arange(-1.0, size + 1)) * spacing
    if sample(_coarse["height"], x[::8], z[::8]).max() < DEEP:
        return False
    height = heights(x, z, spacing)
    slope = np.degrees(np.arctan(np.hypot(height[1:-1, 2:] - height[1:-1, :-2],
                                          height[2:, 1:-1] - height[:-2, 1:-1]) / (2 * spacing)))
    height, x, z = height[1:-1, 1:-1], *np.meshgrid(x[1:-1], z[1:-1])
    seed = _coarse["seed"]
    # Ragged borders between the biomes, instead of the coarse map's pixels.
    bent = [np.clip(((axis + 24.0 * noise.fractal(x, z, seed, channel, 60.0, 4) + WORLD / 2) / COARSE).astype(np.int64), 0,
                    WORLD // int(COARSE) - 1) for axis, channel in ((z, "ragged_z"), (x, "ragged_x"))]
    base = _coarse["texture"][_coarse["biome"][bent[0], bent[1]]]
    base = np.where(height < 2.5 + 1.5 * noise.fractal(x, z, seed, "beach", 40.0, 2), TEXTURES.index("sand"), base)
    rock = noise.smoothstep((slope + 6.0 * noise.fractal(x, z, seed, "crags", 20.0, 3) - 32.0) / 10.0)
    control = base.astype(np.uint32) << 27 | np.uint32(TEXTURES.index("rock") << 22) | (rock * 255).astype(np.uint32) << 14
    shade = 0.88 + 0.12 * noise.fractal(x, z, seed, "shade", 220.0, 4)
    warmth = 0.06 * noise.fractal(x, z, seed, "warmth", 500.0, 3)
    colour = np.stack([shade + warmth, shade, shade - warmth, np.full_like(shade, 0.5)], axis=-1)
    with open(os.path.join(out, f"{rx}_{rz}.raw"), "wb") as f:
        f.write(height.astype("<f4").tobytes())
        f.write(control.astype("<u4").tobytes())
        f.write((np.clip(colour, 0, 1) * 255).astype(np.uint8).tobytes())
    return True


def make_world(out, spacing, size):
    os.makedirs(out, exist_ok=True)
    for name in os.listdir(out):
        os.remove(os.path.join(out, name))
    load_coarse()
    half = round(WORLD / (size * spacing)) // 2
    jobs = [(rx, rz, size, spacing, out) for rz in range(-half, half) for rx in range(-half, half)]
    # The workers inherit the coarse layers.
    with multiprocessing.get_context("fork").Pool(min(12, os.cpu_count())) as pool:
        kept = sum(pool.imap_unordered(region, jobs))
    with open(os.path.join(out, "world.json"), "w") as f:
        json.dump({"spacing": spacing, "region_size": size, "regions": kept, "possible": len(jobs)}, f)
    return kept, len(jobs)


# -- Ground textures ------------------------------------------------------------

# Two colours the dabs of paint lie between, how many there are, their length
# and width in pixels, how much they turn (1 is any way) and the roughness.
PAINTS = {
    "grass": ((66, 100, 42), (112, 148, 64), 14000, 54, 6, 0.3, 0.95),
    "dry_grass": ((140, 122, 62), (190, 170, 98), 14000, 54, 6, 0.3, 0.95),
    "rock": ((92, 88, 86), (150, 142, 132), 1600, 120, 52, 0.25, 0.85),
    "sand": ((178, 154, 108), (208, 186, 138), 2600, 130, 26, 0.12, 0.9),
    "snow": ((206, 216, 230), (244, 246, 250), 1800, 130, 60, 1.0, 0.6),
    "forest_floor": ((62, 66, 36), (96, 98, 50), 11000, 30, 10, 1.0, 0.95),
}


def make_texture(name):
    """A tile of overlapping dabs of paint: (albedo and height, normal and
    roughness), RGBA, 8 bits."""
    dark, light, count, length, width, turn, rough = PAINTS[name]
    n = TEXTURE_SIDE
    rng = np.random.default_rng(TEXTURES.index(name))
    colour = np.tile((np.array(dark) + light) / 2.0, (n, n, 1))
    height = np.zeros((n, n))
    reach = int(length * 0.6) + 2
    dz, dx = np.mgrid[-reach:reach + 1, -reach:reach + 1]
    for i in range(count):
        angle = np.pi * (0.5 + turn * (rng.random() - 0.5))
        scale = 0.6 + 0.6 * rng.random()
        along = (dx * np.cos(angle) + dz * np.sin(angle)) / (length / 2 * scale)
        across = (dz * np.cos(angle) - dx * np.sin(angle)) / (width / 2 * scale)
        inside = 1.0 - along ** 2 - across ** 2
        cover = np.clip(inside * 4.0, 0.0, 1.0)[..., None] * 0.85
        rows, columns = (rng.integers(n) + dz) % n, (rng.integers(n) + dx) % n
        # The bristles leave streaks along the dab.
        streaks = 1.0 + 0.06 * np.sin(across * 9.0 + rng.random() * 6.0)
        mix = rng.random()
        paint = (np.array(dark) * (1 - mix) + np.array(light) * mix) * streaks[..., None]
        colour[rows, columns] = colour[rows, columns] * (1 - cover) + paint * cover
        lift = 0.3 + 0.5 * mix + 0.2 * np.clip(inside, 0, 1)
        height[rows, columns] = height[rows, columns] * (1 - cover[..., 0]) + lift * cover[..., 0]
    slope_x = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 4.0
    slope_z = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 4.0
    normal = np.stack([-slope_x, slope_z, np.ones_like(height)], axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    albedo = np.concatenate([np.clip(colour, 0, 255), height[..., None] * 255], axis=-1)
    normals = np.concatenate([(normal * 0.5 + 0.5) * 255, np.full((n, n, 1), rough * 255)], axis=-1)
    return albedo.astype(np.uint8), normals.astype(np.uint8)


def make_textures(out):
    os.makedirs(out, exist_ok=True)
    with multiprocessing.get_context("fork").Pool(len(TEXTURES)) as pool:
        for i, (albedo, normals) in enumerate(pool.imap(make_texture, TEXTURES)):
            with open(os.path.join(out, f"{i}_{TEXTURES[i]}.raw"), "wb") as f:
                f.write(albedo.tobytes() + normals.tobytes())

#!/usr/bin/env python3
"""Makes the texture of the old machines that the cogwoods grew round (#456; docs/design/trees-and-foliage.md, "The trees that aren't of this earth"), in assets/trees/textures/:
brass that stood outside for a hundred years.

    tools/generate_machine_textures.py                    # what is missing or draft
    tools/generate_machine_textures.py --only old_metal
    godot --headless --import

old_metal_albedo.webp, old_metal_normal.webp and old_metal_surface.webp (R how open to the sky, G roughness, B metal, as scenes/world/painterly_prop.gdshader reads it) are three
bands beside each other, each SIDE / 3 wide, that repeat from top to bottom: brass, brown where hands and rain wore it and with verdigris in its hollows; copper, which is
nearly all verdigris; and iron, dark and rusty. tools/tree_machines.gd has the same bands. All of it is drawn here, from noise: nothing is of a scan. It needs numpy and
Pillow. Rules for --only, --all, --force and the manifest: tools/blender/asset_manifest.py.
"""

import argparse
import os
import sys

import numpy as np
from PIL import Image

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "tools"))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import asset_manifest  # noqa: E402
import generate_tree_scans as scans  # noqa: E402

PROG = "generate_machine_textures.py"
OUT = "res://assets/trees/textures/"
SIDE = 1024
KINDS = ("albedo", "normal", "surface")
# Of each band: its bare metal, dark and light, what covers it, dark and light, which share of it is covered, and how much of a metal the bare part is.
BANDS = (
    (("#94742e", "#e6c266"), ("#6d6f45", "#a3a878"), 0.1, 1.0),
    (("#5a4a2a", "#8f7648"), ("#4a6050", "#86a088"), 0.6, 0.8),
    (("#211d1a", "#4a423a"), ("#3b2013", "#6d3f22"), 0.45, 0.6),
)


def noise(seed, across, down, octaves=5, falls=0.55):
    """Clouds of noise that repeat on every side, 0 to 1, evenly shared out: [across] and [down] of them on the first octave."""
    chance, found = np.random.default_rng(seed), np.zeros((SIDE, SIDE))
    for octave in range(octaves):
        columns, rows = across << octave, down << octave
        grid = chance.random((rows, columns))
        x, y = np.arange(SIDE) * columns / SIDE, np.arange(SIDE) * rows / SIDE
        i, j, u, v = x.astype(int), y.astype(int), x % 1.0, y % 1.0
        u, v = u * u * (3 - 2 * u), (v * v * (3 - 2 * v))[:, None]
        top = grid[j][:, i] * (1 - u) + grid[j][:, (i + 1) % columns] * u
        below = grid[(j + 1) % rows][:, i] * (1 - u) + grid[(j + 1) % rows][:, (i + 1) % columns] * u
        found += falls ** octave * (top * (1 - v) + below * v)
    order = np.empty(SIDE * SIDE)
    order[np.argsort(found, axis=None)] = np.linspace(0.0, 1.0, SIDE * SIDE)
    return order.reshape(SIDE, SIDE)


def smooth(low, high, values):
    t = np.clip((values - low) / (high - low), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def between(colors, share):
    low, high = (np.array([int(color[i:i + 2], 16) for i in (1, 3, 5)], np.float64) for color in colors)
    return low + (high - low) * share[..., None]


def old_metal():
    broad, middle, fine, pits, dents = noise(1, 6, 5), noise(2, 14, 12), noise(3, 60, 50, 4), noise(4, 90, 90, 3), noise(5, 9, 9, 2)
    streaks = noise(6, 70, 4, 4)
    covering = 0.55 * broad + 0.3 * middle + 0.15 * fine
    albedo, rough, metal, high = np.zeros((SIDE, SIDE, 3)), np.zeros((SIDE, SIDE)), np.zeros((SIDE, SIDE)), np.zeros((SIDE, SIDE))
    band = np.arange(SIDE) * len(BANDS) // SIDE
    for i, (bare, cover, share, metallic) in enumerate(BANDS):
        here = band == i
        edge = np.quantile(covering[:, here], 1.0 - share)
        covered = smooth(edge - 0.14, edge + 0.12, covering)
        light = np.clip(0.5 * middle + 0.3 * streaks + 0.2 * fine, 0.0, 1.0)
        color = between(bare, light) * (1.0 - 0.35 * smooth(0.8, 1.0, pits))[..., None]
        color = color + (between(cover, 0.6 * fine + 0.4 * streaks) - color) * covered[..., None]
        albedo[:, here] = color[:, here]
        rough[:, here] = (0.35 + 0.35 * middle + 0.3 * covered)[:, here]
        metal[:, here] = (metallic * (1.0 - covered) * (1.0 - 0.4 * smooth(0.8, 1.0, pits)))[:, here]
        high[:, here] = (0.6 * covered * (0.7 + 0.6 * fine) - 0.5 * smooth(0.75, 1.0, pits) + 1.2 * dents)[:, here]
    x, y = np.roll(high, -1, 1) - np.roll(high, 1, 1), np.roll(high, -1, 0) - np.roll(high, 1, 0)
    normal = np.stack([-1.6 * x, 1.6 * y, np.ones_like(x)], -1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    open_to_sky = 1.0 - 0.45 * smooth(0.7, 1.0, pits)
    return {"albedo": albedo, "normal": 127.5 + 127.5 * normal, "surface": 255.0 * np.stack([open_to_sky, rough, metal], -1)}


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the texture of the old machines in the cogwoods.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {"old_metal": [f"{OUT}old_metal_{kind}.webp" for kind in KINDS]}
    for name in manifest.select(PROG, owned, args):
        for kind, picture in old_metal().items():
            res = f"{OUT}{name}_{kind}.webp"
            Image.fromarray(np.clip(np.rint(picture), 0, 255).astype(np.uint8)).save(asset_manifest.abs_path(res), quality=88, method=6)
            scans.write_import(res, {"compress/mode": 2, "compress/normal_map": 1 if kind == "normal" else 0, "mipmaps/generate": True})
        manifest.record(owned[name], asset_manifest.tool_path(__file__), {"source": "drawn from noise by this tool", "licence": "CC0"})
        print(f"{PROG}: wrote {name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

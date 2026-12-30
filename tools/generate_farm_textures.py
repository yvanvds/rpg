#!/usr/bin/env python3
"""Makes the textures of what stands on the fields (#496; docs/design/world-building.md, "The farmland"), in assets/farm/textures/: straw, that lies along the picture's height as on a
roof or a stack, and cloth, coarse and worn. All of it is drawn here, and repeats.

    tools/generate_farm_textures.py                # those that are missing or draft
    tools/generate_farm_textures.py --only straw   # one of them (repeatable)
    godot --headless --import

Each is <id>_albedo.webp and <id>_normal.webp. It needs numpy, scipy and Pillow. Rules for --only, --all, --force and the manifest: tools/blender/asset_manifest.py.
"""

import argparse
import os
import sys

import numpy as np

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "tools"))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import asset_manifest  # noqa: E402
import generate_tree_scans as scans  # noqa: E402
from generate_water_plant_textures import ramp  # noqa: E402

PROG = "generate_farm_textures.py"
OUT = "res://assets/farm/textures/%s_%s.webp"
SIDE = 1024


def waves(rng, across, along, count=24):
    """Noise that repeats, -1 to 1 or so, with [across] and [along] as the most waves in the picture's width and height."""
    y, x = np.mgrid[0:SIDE, 0:SIDE] / SIDE * 2 * np.pi
    found = np.zeros((SIDE, SIDE))
    for _ in range(count):
        found += np.sin(rng.integers(-across, across + 1) * x + rng.integers(-along, along + 1) * y + rng.uniform(0, 2 * np.pi))
    return found / np.sqrt(count / 2)


def straw(rng):
    """Stalks over stalks: each lies more or less downwards, and the last ones lie on top."""
    high = np.zeros((SIDE, SIDE))
    tone = np.zeros((SIDE, SIDE))
    count = 5200
    for i in range(count):
        layer = i / count
        long, half = rng.uniform(0.12, 0.42) * SIDE, rng.uniform(1.5, 3.6)
        turn = rng.normal(0.0, 0.11) if rng.random() < 0.9 else rng.normal(0.0, 0.5)
        bend = rng.normal(0.0, 0.1) * long
        x0, y0 = rng.uniform(0, SIDE, 2)
        t = np.linspace(0, 1, int(long))
        x = x0 + np.sin(turn) * long * t + bend * t * (1 - t)
        y = y0 + np.cos(turn) * long * t
        shade = np.clip(rng.normal(0.52, 0.17), 0.05, 1.0)
        for off in range(-int(np.ceil(half)), int(np.ceil(half)) + 1):
            if abs(off) > half:
                continue
            columns, rows = np.rint(x + off).astype(int) % SIDE, np.rint(y).astype(int) % SIDE
            high[rows, columns] = layer * 1.0 + 0.16 * np.sqrt(1 - (off / half) ** 2)
            tone[rows, columns] = shade + 0.1 * np.sin(t * 9 + i) - 0.12 * (np.abs(t * long % 90 - 45) < 1.5)
    around = sum(np.roll(high, (dy, dx), (0, 1)) for dy in (-6, 0, 6) for dx in (-9, -5, 0, 5, 9)) / 15
    deep = np.clip((around - high) * 2.2, 0, 1)
    rgb = ramp(np.clip(tone + 0.06 * waves(rng, 3, 2), 0, 1), "#6b552c", "#ac8d4c", "#dcc584")
    grey = rgb @ np.array([0.2126, 0.7152, 0.0722])
    weathered = np.clip(0.38 + 0.1 * waves(rng, 3, 3), 0, 0.8)[..., None]
    rgb = rgb * (1 - weathered) + (grey[..., None] * np.array([1.05, 1.0, 0.9])) * weathered
    return rgb * (1 - 0.72 * deep)[..., None], high * 5.0


def cloth(rng):
    y, x = np.mgrid[0:SIDE, 0:SIDE] / SIDE
    threads = 88
    u, v = x * threads + 0.12 * waves(rng, 9, 9), y * threads + 0.12 * waves(rng, 9, 9)
    over = (np.floor(u) + np.floor(v)) % 2
    round_u, round_v = np.sqrt(np.clip(1 - (2 * (u % 1) - 1) ** 2, 0, 1)), np.sqrt(np.clip(1 - (2 * (v % 1) - 1) ** 2, 0, 1))
    high = np.where(over > 0, round_u, round_v)
    each = rng.normal(0, 1, (threads * 2, threads * 2))
    tone = 0.5 + 0.09 * each[np.floor(v).astype(int) % (2 * threads), np.floor(u).astype(int) % threads] + 0.1 * waves(rng, 4, 4) + 0.05 * waves(rng, 14, 14)
    rgb = ramp(np.clip(tone, 0, 1), "#5d564a", "#8d8471", "#b8ae98")
    dirty = np.clip(0.25 * waves(rng, 3, 3) + 0.1, 0, 0.6)[..., None]
    rgb = rgb * (1 - dirty) + np.array([0.12, 0.085, 0.05]) * dirty
    return rgb * (0.55 + 0.45 * high)[..., None], high * 1.6 + 1.5 * waves(rng, 5, 7)


MAKERS = {"straw": straw, "cloth": cloth}


def make(name):
    rgb, high = MAKERS[name](np.random.default_rng([496, len(name)]))
    slope_x = (np.roll(high, -1, 1) - np.roll(high, 1, 1)) / 2
    slope_y = (np.roll(high, -1, 0) - np.roll(high, 1, 0)) / 2
    # As OpenGL has it: green is up.
    normal = np.dstack([-slope_x, slope_y, np.ones_like(high)])
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    for what, picture in (("albedo", np.clip(rgb, 0, 1) ** (1 / 2.2)), ("normal", normal * 0.5 + 0.5)):
        scans.save(picture, OUT % (name, what), quality=90)
        scans.write_import(OUT % (name, what), {"compress/mode": 2, "mipmaps/generate": True, **({"compress/normal_map": 1} if what == "normal" else {})})
    print(f"{PROG}: {name}")


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the textures of what stands on the fields.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {name: [OUT % (name, what) for what in ("albedo", "normal")] for name in MAKERS}
    for name in manifest.select(PROG, owned, args) or []:
        make(name)
        manifest.record(owned[name], asset_manifest.tool_path(__file__))


if __name__ == "__main__":
    main()

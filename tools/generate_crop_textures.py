#!/usr/bin/env python3
"""Makes the one texture of what grows on the fields (#496; docs/design/world-building.md, "The farmland"), assets/plants/textures/crops.webp.

    tools/generate_crop_textures.py            # when it is missing or draft
    godot --headless --import

Where what is on it is in CELLS, which tools/generate_crops.gd has too. All of it is drawn here: straw, ears of wheat and of barley, leaves of beans and cabbages, a petal; and for those that
stand farther away a whole stand of each, as one sees it from the side: drawn as the meshes near by are put together, or one would see them change.

It needs numpy and Pillow. Rules for --only, --all, --force and the manifest: tools/blender/asset_manifest.py.
"""

import argparse
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "tools"))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import asset_manifest  # noqa: E402
import generate_tree_scans as scans  # noqa: E402
from generate_water_plant_textures import Bunch, grain, linear, ramp  # noqa: E402

PROG = "generate_crop_textures.py"
OUT = "res://assets/plants/textures/crops.webp"
SIDE = 2048
# Name -> x, y, width and height in pixels. As CELLS in tools/generate_crops.gd.
CELLS = {
    "straw": (0, 0, 64, 1024), "straw_leaf": (64, 0, 96, 1024), "stalk": (160, 0, 64, 1024),
    "wheat_ear": (256, 0, 128, 512), "barley_ear": (384, 0, 256, 512), "green_leaf": (256, 512, 128, 512),
    "bean_leaf": (640, 0, 256, 256), "bean_flower": (640, 256, 256, 256), "petal": (384, 512, 256, 256),
    "cabbage_a": (1024, 0, 512, 512), "cabbage_b": (1536, 0, 512, 512), "cabbage_stand": (1024, 512, 1024, 512),
    "wheat_stand": (0, 1024, 1024, 512), "barley_stand": (1024, 1024, 1024, 512), "flax_stand": (0, 1536, 1024, 512), "bean_stand": (1024, 1536, 1024, 512),
}
# Metres that a stand is wide and high.
STAND = {"wheat_stand": (1.3, 1.08), "barley_stand": (1.3, 0.94), "flax_stand": (1.3, 0.74), "bean_stand": (1.3, 1.2), "cabbage_stand": (1.86, 0.42)}
STRAW = ("#8f6f34", "#c79d4c", "#e6c574")
PALE = ("#97864a", "#cdbb72", "#eadfa2")


def places(cell):
    wide, high = CELLS[cell][2:]
    y, x = np.mgrid[0:high, 0:wide]
    return (x + 0.5) / wide * 2 - 1, 1 - (y + 0.5) / high


class Drawn(Bunch):
    """A picture of a cell in metres, its foot in the middle of the lower edge, whose pixels need not be square."""

    def __init__(self, cell, wide, high):
        self.finer, self.size, self.middle = 3, CELLS[cell][2:], wide / 2
        self.scale = self.size[0] * self.finer / wide, self.size[1] * self.finer / high
        self.image = Image.new("RGBA", (self.size[0] * self.finer, self.size[1] * self.finer), (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.image)

    def at(self, place):
        return (place[0] + self.middle) * self.scale[0], self.image.size[1] - place[1] * self.scale[1]

    def shape(self, points, color):
        self.draw.polygon([self.at(one) for one in points], fill=tuple(int(v * 255) for v in np.clip(color, 0, 1) ** (1 / 2.2)) + (255,))

    def blob(self, middle, wide, high, turn, color, corners=14):
        turns = np.linspace(0, 2 * np.pi, corners, endpoint=False)
        x, y = wide * np.cos(turns), high * np.sin(turns)
        self.shape(np.column_stack([middle[0] + x * np.cos(turn) - y * np.sin(turn), middle[1] + x * np.sin(turn) + y * np.cos(turn)]), color)


def long_leaf(cell):
    """A blade, or a stalk: with lines along it."""
    x, y = places(cell)
    rng = np.random.default_rng([496, sum(map(ord, cell))])
    colors = {"straw": STRAW, "straw_leaf": ("#8a7038", "#bd9c55", "#dcc383"), "stalk": ("#6c7a38", "#7d9145", "#94a457"), "green_leaf": ("#42642c", "#5f8538", "#8aa050")}[cell]
    lines = 0.12 * grain((1, x.shape[1]), (1, 3), rng) + 0.08 * grain(x.shape, (110, 5), rng)
    light = 1.0 + lines - 0.22 * x ** 2 + 0.1 * grain(x.shape, (160, 40), rng)
    rgb = ramp(0.45 + 0.2 * (y - 0.4) + 0.16 * grain(x.shape, (140, 30), rng), *colors) * np.clip(light, 0.4, 1.8)[..., None]
    if cell in ("straw", "stalk"):
        away = np.abs((y * 4 + 0.5) % 1 - 0.5) / 4
        return rgb * (1 - 0.4 * np.exp(-(away / 0.004) ** 2))[..., None], np.ones(x.shape, bool)
    half = 0.94 * np.minimum(1.0, np.clip((1.0 - y) / 0.6, 0, 1) ** 0.8) * np.minimum(1.0, 0.5 + y / 0.25)
    return rgb, np.abs(x) < half


def ear(bunch, foot, way, long, wide, colors, rng, light=1.0, beard=0.0, rows=11):
    """An ear from [foot] towards [way]: grains one over another at both sides, each with a [beard] of so many metres."""
    way = np.array(way) / np.hypot(*way)
    aside = np.array([-way[1], way[0]])
    for i in range(rows):
        t = (i + 0.3) / rows
        for side in (-1, 1, 0):
            at = foot + way * long * t + aside * side * wide * 0.42 * (1 - 0.35 * t)
            if beard:
                tip = at + way * beard * rng.uniform(0.8, 1.15) + aside * side * beard * rng.uniform(0.12, 0.3)
                bunch.tapered([at, (at + tip) / 2 + aside * side * 0.004, tip], lambda s: 0.0011 * (1 - 0.6 * s), lambda s: ramp(np.array(0.75), *colors) * light)
        for side in (-1, 1, 0):
            at = foot + way * long * (t + (0.03 if side == 0 else 0.0)) + aside * side * wide * 0.42 * (1 - 0.35 * t)
            shade = light * rng.uniform(0.8, 1.15) * (0.82 if side < 0 else 1.05)
            bunch.blob(at, long / rows * 0.95, wide * 0.3 * (1 - 0.3 * t), np.arctan2(way[1], way[0]) + side * 0.35, ramp(np.array(rng.uniform(0.45, 0.95)), *colors) * shade)


def wheat_ear(cell):
    bunch = Drawn(cell, 0.034, 0.12)
    ear(bunch, np.array([0.0, 0.004]), (0.0, 1.0), 0.104, 0.019, ("#a5803a", "#d3aa57", "#ecce86"), np.random.default_rng(1), beard=0.008, rows=10)
    return bunch.picture()


def barley_ear(cell):
    bunch = Drawn(cell, 0.075, 0.19)
    ear(bunch, np.array([0.0, 0.004]), (0.0, 1.0), 0.085, 0.017, ("#a69550", "#d6c680", "#f0e6b4"), np.random.default_rng(2), beard=0.095, rows=11)
    return bunch.picture()


def bean_leaf(cell):
    x, y = places(cell)
    rng = np.random.default_rng(3)
    half = 0.72 * np.sin(np.pi * np.clip(0.03 + 0.97 * y, 0, 1) ** 0.85) ** 0.75
    vein = np.exp(-(x / 0.03) ** 2) + 0.6 * np.exp(-((((y - 0.45 * np.abs(x)) * 7) % 1 - 0.5) / 0.09) ** 2) * (np.abs(x) < half)
    rgb = ramp(0.4 + 0.13 * grain(x.shape, (40, 40), rng) + 0.3 * vein, "#3f6238", "#5b8450", "#8fae74")
    return rgb * np.where(x > 0, 1.08, 0.9)[..., None], np.abs(x) < half


def bean_flower(cell):
    """White, with the black mark that a broad bean has."""
    bunch = Drawn(cell, 0.05, 0.05)
    rng = np.random.default_rng(4)
    for x, y, size in ((-0.012, 0.012, 0.011), (0.011, 0.016, 0.012), (-0.002, 0.03, 0.013)):
        bunch.blob((x, y + 0.004), size, size * 0.85, 0.3, linear("#e6e0d6"))
        bunch.blob((x - size * 0.4, y - 0.001), size * 0.62, size * 0.5, -0.4, linear("#f6f2ea"))
        bunch.blob((x + size * 0.42, y - 0.001), size * 0.62, size * 0.5, 0.4, linear("#f1ece2"))
        bunch.blob((x + size * rng.uniform(-0.45, 0.45), y - 0.003), size * 0.22, size * 0.3, rng.uniform(-0.6, 0.6), linear("#4d3b46"))
    return bunch.picture()


def petal(cell):
    x, y = places(cell)
    veins = 0.5 + 0.5 * np.sin(np.arctan2(x, y + 0.4) * 38)
    light = 0.78 + 0.18 * y - 0.08 * veins
    half = np.where(y < 0.6, 0.12 + 0.8 * np.sin(np.clip(y / 0.6, 0, 1) * np.pi / 2) ** 1.4, 0.92 * np.sqrt(np.clip(1 - ((y - 0.6) / 0.39) ** 2, 0, 1)))
    return np.clip(light, 0, 1)[..., None] * np.ones(3), np.abs(x) < half


def cabbage(cell):
    """A leaf, broad and frilled, with a pale rib and its veins."""
    x, y = places(cell)
    rng = np.random.default_rng([5, ord(cell[-1])])
    turn = np.arctan2(x, y - 0.35)
    far = np.hypot(x / 0.92, (y - 0.45) / 0.54)
    rim = 0.93 + 0.035 * np.sin(turn * 9 + 1) + 0.03 * np.sin(turn * 21 + 2.0 * ord(cell[-1])) + 0.05 * grain(x.shape, (60, 60), rng) * 0.4
    solid = far < rim
    middle = np.exp(-(x / (0.09 * (1.15 - y))) ** 2)
    side = ((y - 0.75 * np.abs(x)) * 6.5) % 1
    vein = np.exp(-((side - 0.5) / 0.055) ** 2) * np.clip(1.1 - far, 0, 1)
    small = np.exp(-((((y + 1.4 * np.abs(x)) * 21) % 1 - 0.5) / 0.12) ** 2) * 0.35
    between = 0.5 + 0.5 * np.cos(2 * np.pi * (side - 0.5))
    t = 0.4 + 0.1 * grain(x.shape, (70, 70), rng) + 0.08 * grain(x.shape, (14, 14), rng) - 0.18 * between * 0.6 + 0.5 * vein + 0.12 * small
    rgb = ramp(t, "#3d6a55", "#6d9a7c", "#b4cdaa")
    rgb = rgb * (1 - 0.75 * middle[..., None]) + linear("#cfdcc0") * 0.75 * middle[..., None]
    rgb = rgb * (0.82 + 0.3 * np.clip(far, 0, 1))[..., None]
    for _ in range(7):
        # Where a caterpillar was.
        cx, cy, r = rng.uniform(-0.7, 0.7), rng.uniform(0.3, 0.92), rng.uniform(0.012, 0.035)
        solid &= np.hypot(x - cx, (y - cy) * 0.9 * 2) > r * (1 + 0.3 * grain(x.shape, (12, 12), rng))
    return rgb, solid


def body(bunch, wide, high, colors, rng, ragged=0.05):
    """What is behind the first stalks: dark, and closed up to about [high]."""
    for layer, (lower, light) in enumerate(((0.0, 0.34), (0.09, 0.46), (0.2, 0.58))):
        x = np.linspace(-wide / 2, wide / 2, 160)
        top = high * (1 - lower) + ragged * high * (np.interp(x, np.linspace(-wide / 2, wide / 2, 40), rng.normal(0, 1, 40)) + 0.6 * rng.normal(0, 1, 160))
        bunch.shape([(-wide / 2, -0.01), *zip(x, top), (wide / 2, -0.01)], ramp(np.array(0.35), *colors) * light)


def grain_stand(cell):
    wide, high = STAND[cell]
    is_wheat = cell == "wheat_stand"
    rng = np.random.default_rng([6, len(cell)])
    bunch = Drawn(cell, wide, high)
    colors, tall = (STRAW, 0.93) if is_wheat else (PALE, 0.76)
    body(bunch, wide, tall * 0.86, colors, rng)
    count = 150
    for i in range(count):
        front = i / count
        light = 0.6 + 0.5 * front * rng.uniform(0.85, 1.1)
        foot = rng.uniform(-wide / 2, wide / 2)
        up = tall * rng.uniform(0.86, 1.04)
        lean = rng.normal(0.02, 0.05)
        stalk = np.array([[foot + lean * t ** 2, up * t] for t in np.linspace(0, 1, 8)])
        bunch.tapered(stalk, lambda t: 0.0032 * (1 - 0.4 * t), lambda t: ramp(np.array(0.3 + 0.5 * t), *colors) * light * (0.45 + 0.55 * min(t / 0.6, 1)))
        for _ in range(2):
            t, side = rng.uniform(0.3, 0.8), rng.choice([-1, 1])
            start, long = np.array([foot + lean * t ** 2, up * t]), rng.uniform(0.12, 0.22)
            bunch.tapered([start + long * np.array([side * 0.7 * s, 0.6 * s - 0.9 * s ** 2]) for s in np.linspace(0, 1, 6)], lambda s: 0.0055 * (1 - s ** 2), lambda s: ramp(np.array(0.5), *colors) * light * 0.8)
        way = (lean * 2 + rng.normal(0.0, 0.14 if is_wheat else 0.35), 1.0)
        ear(bunch, stalk[-1], way, 0.095, 0.021, colors, rng, light * 1.12, beard=0.0 if is_wheat else 0.08, rows=5)
    return bunch.picture()


def flax_stand(cell):
    wide, high = STAND[cell]
    rng = np.random.default_rng(7)
    bunch = Drawn(cell, wide, high)
    greens = ("#4b6b3c", "#6c8f50", "#94ab68")
    body(bunch, wide, 0.5, greens, rng, 0.07)
    count = 210
    for i in range(count):
        front = i / count
        light = 0.6 + 0.5 * front * rng.uniform(0.85, 1.1)
        foot, up, lean = rng.uniform(-wide / 2, wide / 2), rng.uniform(0.5, 0.66), rng.normal(0.0, 0.05)
        stalk = np.array([[foot + lean * t ** 2, up * t] for t in np.linspace(0, 1, 7)])
        bunch.tapered(stalk, lambda t: 0.0024 * (1 - 0.4 * t), lambda t: ramp(np.array(t), *greens) * light * (0.45 + 0.55 * min(t / 0.6, 1)))
        for t in np.linspace(0.25, 0.92, 8):
            side = rng.choice([-1, 1])
            start = np.array([foot + lean * t ** 2, up * t])
            bunch.tapered([start, start + (side * 0.013, 0.02), start + (side * 0.02, 0.034)], lambda s: 0.0024 * (1 - s), lambda s: ramp(np.array(0.6), *greens) * light * 0.9)
        if rng.random() < 0.8:
            bunch.blob(stalk[-1] + (rng.normal(0, 0.012), 0.004), rng.uniform(0.009, 0.0135), rng.uniform(0.006, 0.01), rng.uniform(-0.4, 0.4), ramp(np.array(rng.random()), "#4a63c4", "#6f8ae0", "#a3b6f0") * (0.75 + 0.35 * front))
    return bunch.picture()


def bean_stand(cell):
    wide, high = STAND[cell]
    rng = np.random.default_rng(8)
    bunch = Drawn(cell, wide, high)
    greens = ("#36553a", "#527a4c", "#84a469")
    body(bunch, wide, 0.86, greens, rng, 0.08)
    count = 30
    for i in range(count):
        front = i / count
        light = 0.55 + 0.55 * front * rng.uniform(0.9, 1.1)
        foot, up, lean = rng.uniform(-wide / 2, wide / 2), rng.uniform(0.86, 1.1), rng.normal(0.0, 0.06)
        for t in np.linspace(0.1, 1.0, 15):
            for side in (-1, 1):
                at = np.array([foot + lean * t ** 2 + side * rng.uniform(0.02, 0.09), up * t + rng.uniform(-0.03, 0.03)])
                size = rng.uniform(0.03, 0.046) * (1.1 - 0.35 * t)
                bunch.blob(at, size * 1.35, size * 0.72, side * rng.uniform(-0.5, 0.6), ramp(np.array(rng.uniform(0.2, 0.85)), *greens) * light * (0.5 + 0.5 * t) * rng.uniform(0.85, 1.15))
            if 0.35 < t < 0.9 and rng.random() < 0.5:
                at = np.array([foot + lean * t ** 2 + rng.uniform(-0.04, 0.04), up * t])
                bunch.blob(at, 0.013, 0.01, 0.0, linear("#ece7dc") * (0.7 + 0.35 * front))
                bunch.blob(at + (0.002, -0.002), 0.004, 0.004, 0.0, linear("#2a2026"))
    return bunch.picture()


def cabbage_stand(cell):
    """Three of them beside each other."""
    wide, high = STAND[cell]
    rng = np.random.default_rng(9)
    bunch = Drawn(cell, wide, high)
    greens = ("#2f5546", "#648f75", "#a9c4a2")
    for i in range(3):
        x = (i - 1) * wide / 3 + rng.uniform(-0.05, 0.05)
        for layer in range(3):
            for k in np.linspace(-1, 1, 7 - layer):
                long = (0.24 - 0.045 * layer) * rng.uniform(0.9, 1.1)
                turn = np.pi / 2 - k * (1.25 - 0.3 * layer)
                at = np.array([x, 0.05 + 0.045 * layer]) + long * 0.55 * np.array([np.cos(turn), np.sin(turn) * 0.8])
                bunch.blob(at, long * 0.6, long * 0.42, turn, ramp(np.array(rng.uniform(0.25, 0.75)), *greens) * (0.55 + 0.2 * layer) * rng.uniform(0.9, 1.1))
        bunch.blob((x, 0.2), 0.115, 0.1, 0.0, ramp(np.array(0.75), *greens) * 1.0)
        bunch.blob((x - 0.02, 0.22), 0.07, 0.06, 0.4, ramp(np.array(0.95), *greens) * 1.05)
    return bunch.picture()


MAKERS = {"straw": long_leaf, "straw_leaf": long_leaf, "stalk": long_leaf, "green_leaf": long_leaf, "wheat_ear": wheat_ear, "barley_ear": barley_ear, "bean_leaf": bean_leaf, "bean_flower": bean_flower,
          "petal": petal, "cabbage_a": cabbage, "cabbage_b": cabbage, "cabbage_stand": cabbage_stand, "wheat_stand": grain_stand, "barley_stand": grain_stand, "flax_stand": flax_stand, "bean_stand": bean_stand}


def make():
    sheet = np.zeros((SIDE, SIDE, 4))
    for cell, (x, y, wide, high) in CELLS.items():
        rgb, alpha = MAKERS[cell](cell)
        alpha = np.asarray(alpha, float)
        solid = alpha > 0.5
        if alpha.dtype == bool or cell in ("bean_leaf", "petal", "cabbage_a", "cabbage_b", "straw_leaf", "green_leaf"):
            rgb = np.where(solid[..., None], rgb, rgb[solid].mean(axis=0))
        sheet[y:y + high, x:x + wide] = np.dstack([np.clip(rgb, 0, 1) ** (1 / 2.2), np.clip(alpha, 0, 1)])
        print(f"{PROG}: {cell}, {solid.mean():.0%} of its cell", flush=True)
    scans.save(sheet, OUT, quality=90, alpha_quality=100)
    scans.write_import(OUT, {"compress/mode": 2, "mipmaps/preserve_alpha_test_coverage": True, "mipmaps/alpha_test_threshold": 0.5})


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the texture of what grows on the fields.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    if manifest.select(PROG, {"crops": [OUT]}, args):
        make()
        manifest.record([OUT], asset_manifest.tool_path(__file__))


if __name__ == "__main__":
    main()

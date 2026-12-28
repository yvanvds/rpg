#!/usr/bin/env python3
"""Makes the one texture of the water plants (#418; docs/design/trees-and-foliage.md, "The water plants"),
assets/plants/textures/water_plants.webp.

    tools/generate_water_plant_textures.py            # when it is missing or draft
    godot --headless --import

Where what is on it is in CELLS, which tools/generate_water_plants.gd has too. No library had a scan of a reed, a bulrush or a water lily under
CC0 on 2026-12-28, so all of it is drawn here, but the leaf of the starmallow, which is a scanned one of ivy: long leaves, a stalk, the plume of a reed,
the head of a bulrush, petals and the pads of a lily. And whole bunches of reeds and of bulrushes, for those that stand farther away: drawn as the
meshes near by are put together, or one would see them change.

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

PROG = "generate_water_plant_textures.py"
OUT = "res://assets/plants/textures/water_plants.webp"
SIDE = 2048
# Name -> x, y, width and height in pixels. As CELLS in tools/generate_water_plants.gd.
CELLS = {
    "blade": (0, 0, 96, 1024), "blade_dry": (96, 0, 96, 1024), "reed_stalk": (192, 0, 64, 1024),
    "head": (256, 0, 128, 512), "petal": (256, 512, 256, 256), "fall": (256, 768, 256, 256),
    "mallow_leaf": (512, 0, 384, 384), "star_petal": (512, 384, 256, 384), "lily_petal": (512, 768, 192, 256), "plume": (768, 384, 256, 512),
    "pad_a": (1024, 0, 512, 512), "pad_b": (1536, 0, 512, 512), "pad_c": (1024, 512, 512, 512),
    "reeds_a": (0, 1024, 640, 1024), "reeds_b": (640, 1024, 640, 1024), "bulrushes": (1280, 1024, 640, 1024),
}
IVY = "LeafSet017"
# On the scan: the box of a whole leaf.
IVY_LEAF = (0.055, 0.36, 0.415, 0.69)
# Metres that the bunches are wide and high.
BUNCH = {"reeds_a": (1.9, 3.04), "reeds_b": (1.9, 3.04), "bulrushes": (1.4, 2.24)}


def linear(color):
    return np.array([int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)]) ** 2.2


def ramp(t, *colors):
    """From the first of the [colors] to the last, for [t] from 0 to 1."""
    known = np.array([linear(color) for color in colors])
    at = np.clip(t, 0, 1) * (len(colors) - 1)
    return np.stack([np.interp(at, np.arange(len(colors)), known[:, k]) for k in range(3)], axis=-1)


def places(cell):
    """Of each pixel how far to the right it is, -1 to 1, and how far up, 0 to 1."""
    wide, high = CELLS[cell][2:]
    y, x = np.mgrid[0:high, 0:wide]
    return (x + 0.5) / wide * 2 - 1, 1 - (y + 0.5) / high


def grain(shape, sigma, rng):
    """Smooth noise with a mean of 0 and a deviation of 1."""
    small = [max(4, int(np.ceil(n / s))) for n, s in zip(shape, sigma)]
    image = Image.fromarray(rng.normal(0, 1, small).astype(np.float32)).resize((shape[1], shape[0]), Image.BICUBIC)
    values = np.asarray(image)
    return (values - values.mean()) / values.std()


def blade(cell):
    """A long leaf with parallel veins: green, or dry."""
    x, y = places(cell)
    rng = np.random.default_rng([418, len(cell)])
    veins = np.sin(x * 41) * 0.05 + 0.1 * grain((1, x.shape[1]), (1, 3), rng) + 0.06 * grain(x.shape, (90, 6), rng)
    light = 1.0 + veins + 0.3 * np.exp(-(x / 0.06) ** 2) - 0.12 * np.abs(x) + 0.12 * grain(x.shape, (200, 40), rng)
    dry = cell == "blade_dry"
    rgb = ramp(0.45 + 0.2 * (y - 0.5) + 0.25 * grain(x.shape, (160, 30), rng), "#6b5433", "#a5895a", "#c9b384") if dry else \
        ramp(0.2 + 0.55 * y + 0.12 * grain(x.shape, (200, 30), rng), "#3b5a24", "#5c7e33", "#86993f")
    if not dry:
        # The tip goes dry first, and spots here and there.
        gone = np.clip((y - 0.86) / 0.1 + 0.25 * grain(x.shape, (60, 12), rng), 0, 1)[..., None]
        rgb = rgb * (1 - gone) + ramp(0.5 + 0 * y, "#7a6236", "#a68b55", "#c4ad78") * gone
    half = 0.94 * np.minimum(1.0, np.clip((1.0 - y) / 0.55, 0, 1) ** 0.75) * np.minimum(1.0, 0.7 + y / 0.3)
    return rgb * np.clip(light, 0.3, 2)[..., None], np.abs(x) < half


def reed_stalk(cell):
    x, y = places(cell)
    rng = np.random.default_rng(4182)
    # Round it, and with a node every eighth.
    away = np.abs((y * 8 + 0.5) % 1 - 0.5) / 8
    light = 1.0 - 0.45 * x ** 2 + 0.08 * grain((1, x.shape[1]), (1, 3), rng) + 0.08 * grain(x.shape, (120, 20), rng)
    rgb = ramp(0.35 + 0.5 * y + 0.14 * grain(x.shape, (90, 40), rng), "#8a7a45", "#7f8a40", "#6f8a3a")
    node = np.exp(-(away / 0.0035) ** 2)[..., None]
    return rgb * np.clip(light, 0.3, 2)[..., None] * (1 - 0.45 * node), np.ones(x.shape, bool)


def head(cell):
    """The velvet of a bulrush, which goes round its head."""
    x, y = places(cell)
    rng = np.random.default_rng(4183)
    light = 1.0 + 0.1 * grain(x.shape, (2.5, 2.5), rng) + 0.1 * grain(x.shape, (30, 20), rng)
    rgb = ramp(0.45 + 0.2 * grain(x.shape, (60, 60), rng) + 0.15 * y, "#3a2214", "#57341d", "#7a5130")
    return rgb * np.clip(light, 0.4, 1.8)[..., None], np.ones(x.shape, bool)


def petal(cell):
    """Nearly white, so that the colour of a flower is that of its mesh; the fall of an iris has its yellow mark itself."""
    x, y = places(cell)
    rng = np.random.default_rng([4184, len(cell)])
    fan = np.arctan2(x, y + 0.4)
    veins = 0.5 + 0.5 * np.sin(fan * {"petal": 34, "fall": 40, "star_petal": 26, "lily_petal": 30}[cell] + 0.6 * grain(x.shape, (60, 60), rng))
    light = {"petal": 0.74, "fall": 0.7, "star_petal": 0.66, "lily_petal": 0.8}[cell] + 0.2 * y - 0.1 * veins * (1 - 0.6 * y) + 0.008 * grain(x.shape, (14, 14), rng)
    rgb = np.clip(light, 0, 1)[..., None] * np.ones(3)
    if cell in ("petal", "fall"):
        across = np.sqrt(np.clip(1 - ((y - 0.62) / 0.37) ** 2, 0, 1))
        half = np.where(y < 0.62, 0.16 + 0.78 * np.sin(np.clip(y / 0.62, 0, 1) * np.pi / 2) ** 1.6, 0.94 * across)
        half = half + 0.03 * np.sin(y * 31)
        if cell == "fall":
            signal = np.exp(-((y - 0.3) / 0.22) ** 4 - (x / 0.42) ** 2)[..., None] * np.clip(0.75 + 0.6 * (veins[..., None] - 0.5), 0, 1)
            rgb = rgb * (1 - signal) + np.array([0.95, 0.55, 0.05]) * signal
    elif cell == "star_petal":
        # Broadest a third up, and pointed, with a deeper line down its middle.
        half = 0.92 * np.sin(np.pi * np.clip(y, 0, 1) ** 0.62) ** 0.8 * np.where(y > 0.35, 1, 0.45 + y / 0.35 * 0.55)
        middle = np.exp(-(x / 0.13) ** 2) * np.clip(1.1 - y, 0, 1)
        rgb = rgb * (1 - 0.3 * middle[..., None] * np.array([0.25, 1.0, 0.7]))
    else:
        half = 0.9 * np.sin(np.pi * np.clip(0.04 + 0.96 * y, 0, 1) ** 0.75) ** 0.6 * np.where(y > 0.3, 1, 0.5 + y / 0.6)
    return rgb, np.abs(x) < half


def mallow_leaf(cell):
    wide, high = CELLS[cell][2:]
    color, alpha = scans.picture(IVY, "Color") ** 2.2, scans.picture(IVY, "Opacity")[..., 0]
    side = alpha.shape[0]
    x0, y0, x1, y1 = (int(v * side) for v in IVY_LEAF)
    light, solid = color[y0:y1, x0:x1] @ scans.GREY, alpha[y0:y1, x0:x1] > 0.5
    light = np.where(solid, light / light[solid].mean(), 1.0)
    # Less of the dark patches than ivy has, and all of its veins.
    light = light / np.maximum(scans.soft(light, 20), 0.2)
    edge = 6
    size = (wide - 2 * edge, high - 2 * edge)
    small = np.pad(np.asarray(Image.fromarray(light.astype(np.float32)).resize(size, Image.LANCZOS)), edge, mode="edge")
    solid = np.pad(np.asarray(Image.fromarray(solid.astype(np.float32)).resize(size, Image.BILINEAR)), edge)
    return ramp(np.clip(small - 0.55, 0, 1), "#3f5f33", "#64854a", "#a6bb7c"), solid > 0.5


def pad(cell):
    """The leaf of a lily from above, round, with a cut from its rim to its middle at the foot of the cell."""
    wide, high = CELLS[cell][2:]
    rng = np.random.default_rng([4185, ord(cell[-1])])
    y, x = np.mgrid[0:high, 0:wide]
    x, y = (x + 0.5) / wide * 2 - 1, 1 - (y + 0.5) / high * 2
    far, turn = np.hypot(x, y), np.arctan2(x, -y)
    rim = 0.95 + 0.012 * np.sin(5 * turn + 1.0) + 0.01 * np.sin(11 * turn) + 0.008 * np.sin(23 * turn + 2.0)
    solid = (far < rim) & ~((np.abs(turn) < 0.05 + {"a": 0.07, "b": 0.12, "c": 0.04}[cell[-1]] * far ** 2) & (y < 0.02))
    # Veins from the middle, each forking on its way out.
    count = 13
    fork = np.clip((far - 0.45) / 0.35, 0, 1)
    between = np.abs(((turn / (2 * np.pi) * count) % 1) - 0.5) * 2
    vein = np.exp(-((1 - between) * far / 0.022) ** 2) + np.exp(-((between - 0.55 * fork) * far / 0.018) ** 2) * (fork > 0)
    t = 0.48 + 0.07 * grain(x.shape, (110, 110), rng) + 0.035 * grain(x.shape, (16, 16), rng) - 0.18 * far ** 3 + 0.22 * np.clip(vein, 0, 1) * (1 - 0.5 * far)
    rgb = ramp(t, "#27461f", "#466f2c", "#7b9a44")
    red = np.clip((far - 0.84) / 0.12 + 0.3 * grain(x.shape, (50, 50), rng), 0, 1)[..., None] * 0.55
    rgb = rgb * (1 - red) + linear("#6e4a2c") * red
    for _ in range({"a": 3, "b": 9, "c": 16}[cell[-1]]):
        # Where something ate at it, or it goes brown.
        cx, cy, r = rng.uniform(-0.75, 0.75), rng.uniform(-0.75, 0.75), rng.uniform(0.02, 0.07)
        spot = np.clip(1.5 - np.hypot(x - cx, y - cy) / r - 0.25 * grain(x.shape, (12, 12), rng), 0, 1)[..., None] * 0.75
        rgb = rgb * (1 - spot) + linear("#8a7434") * spot
    return rgb, solid


# -- Whole bunches -------------------------------------------------------------------

class Bunch:
    """A picture in metres, its foot in the middle of the lower edge, drawn three times too large."""

    def __init__(self, cell, wide, high):
        self.finer = 3
        self.size = CELLS[cell][2:]
        self.scale = self.size[1] * self.finer / high
        self.image = Image.new("RGBA", (self.size[0] * self.finer, self.size[1] * self.finer), (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.image)
        self.middle = wide / 2

    def at(self, place):
        return (place[0] + self.middle) * self.scale, self.image.size[1] - place[1] * self.scale

    def tapered(self, path, half, color):
        """A band along [path], as wide to each side as [half] of how far along it is; [color] too goes by that."""
        path = np.asarray(path, float)
        ahead = np.gradient(path, axis=0)
        ahead /= np.maximum(np.linalg.norm(ahead, axis=1), 1e-6)[:, None]
        aside = np.column_stack([-ahead[:, 1], ahead[:, 0]])
        t = np.linspace(0, 1, len(path))
        widths = np.array([half(v) for v in t])[:, None]
        left, right = path + aside * widths, path - aside * widths
        for i in range(len(path) - 1):
            for one, other, lit in ((left, path, 1.12), (path, right, 0.86)):
                rgb = np.clip(color(t[i]) * lit, 0, 1) ** (1 / 2.2)
                self.draw.polygon([self.at(one[i]), self.at(one[i + 1]), self.at(other[i + 1]), self.at(other[i])], fill=tuple(int(v * 255) for v in rgb) + (255,))

    def picture(self):
        values = np.asarray(self.image).astype(np.float32) / 255.0
        n = self.finer
        high, wide = self.size[1], self.size[0]
        alpha = values[..., 3].reshape(high, n, wide, n).mean(axis=(1, 3))
        rgb = ((values[..., :3] ** 2.2) * values[..., 3:]).reshape(high, n, wide, n, 3).mean(axis=(1, 3)) / np.maximum(alpha, 1e-3)[..., None]
        return scans.filled(rgb, alpha > 0.02), alpha


def plume_on(bunch, top, side, long, rng, tint=1.0, thick=0.0022):
    """The plume of a reed: many thin branches with seeds, that hang over to one [side]."""
    stem = np.array([[top[0] + side * long * 0.35 * t ** 2, top[1] + long * (0.92 * t - 0.12 * t ** 2)] for t in np.linspace(0, 1, 12)])
    for i in range(46):
        t = rng.uniform(0.0, 1.0) ** 0.9
        start = np.array([np.interp(t, np.linspace(0, 1, 12), stem[:, k]) for k in (0, 1)])
        reach = long * (0.4 * np.sin(np.pi * min(0.18 + 0.8 * t, 1)) + 0.05) * rng.uniform(0.6, 1.1)
        way = side * rng.uniform(0.35, 1.0) if rng.random() < 0.72 else -side * rng.uniform(0.2, 0.7)
        rises, falls = rng.uniform(0.35, 0.95), rng.uniform(0.35, 0.8)
        path = [start + reach * np.array([way * s, rises * s - falls * s ** 2]) for s in np.linspace(0, 1, 6)]
        shade = tint * rng.uniform(0.65, 1.2)
        color = ramp(np.array(rng.uniform(0, 1)), "#5a4233", "#87694e", "#b39a78") * shade
        bunch.tapered(path, lambda s: thick * (0.5 + 1.9 * np.sin(np.pi * min(0.15 + s, 1))), lambda s: color * (0.8 + 0.4 * s))
    bunch.tapered(stem, lambda s: thick * 1.1 * (1 - 0.7 * s), lambda s: ramp(np.array(s), "#8a7a4a", "#8a7352"))


def plume(cell):
    bunch = Bunch(cell, 0.24, 0.48)
    plume_on(bunch, np.array([-0.07, 0.0]), 1, 0.44, np.random.default_rng(4186), thick=0.0016)
    return bunch.picture()


def reeds(cell):
    """As _reed() in tools/generate_water_plants.gd puts them together."""
    wide, high = BUNCH[cell]
    rng = np.random.default_rng([4187, ord(cell[-1])])
    bunch = Bunch(cell, wide, high)
    count = 15
    for i in np.argsort(rng.random(count)):
        behind = 1 - i / count
        foot = rng.uniform(-0.56, 0.56)
        tall = rng.uniform(1.95, 2.62) * (1 - 0.95 * foot ** 2)
        lean = 0.32 * foot + rng.uniform(-0.12, 0.12)
        light = 0.72 + 0.42 * (1 - behind) * rng.uniform(0.8, 1.1)
        stalk = np.array([[foot + lean * t ** 2 * tall * 0.6, tall * t] for t in np.linspace(0, 1, 16)])
        bunch.tapered(stalk, lambda t: 0.0068 * (1 - 0.55 * t), lambda t: ramp(np.array(t), "#7d6c3e", "#7f8a40", "#6f8a3a") * light * (0.5 + 0.5 * min(t / 0.35, 1)))
        for k in range(7):
            t = 0.2 + 0.72 * k / 6 + rng.uniform(-0.03, 0.03)
            start = np.array([np.interp(t, np.linspace(0, 1, 16), stalk[:, j]) for j in (0, 1)])
            side = 1 if (k + i) % 2 else -1
            long = rng.uniform(0.34, 0.6) * (1.15 - 0.5 * abs(t - 0.6))
            out, rise, fall = rng.uniform(0.25, 0.85), rng.uniform(0.75, 1.0), rng.uniform(0.15, 0.7)
            path = [start + long * np.array([side * out * s * (0.75 + 0.35 * s), rise * s - fall * s ** 2]) for s in np.linspace(0, 1, 9)]
            dry = rng.random() < 0.1 + 0.5 * (k == 0)
            colors = ("#8a7244", "#b39a68", "#c4ad78") if dry else ("#46652a", "#5f8235", "#8b9d45")
            shade = light * rng.uniform(0.8, 1.15) * (0.6 + 0.4 * min(t / 0.45, 1))
            bunch.tapered(path, lambda s: 0.0125 * min(1.0, 0.45 + 2.5 * s) * (1 - s ** 2.4) + 0.001, lambda s: ramp(np.array(s), *colors) * shade)
        if rng.random() < 0.55:
            plume_on(bunch, stalk[-1], 1 if rng.random() < 0.7 else -1, rng.uniform(0.28, 0.4), rng, light)
    return bunch.picture()


def bulrushes(cell):
    """As _bulrush() there."""
    wide, high = BUNCH[cell]
    rng = np.random.default_rng(4188)
    bunch = Bunch(cell, wide, high)
    count = 34
    for i in range(count):
        front = i / count
        light = 0.7 + 0.42 * front * rng.uniform(0.85, 1.1)
        foot = rng.uniform(-0.3, 0.3)
        tall = rng.uniform(1.25, 2.0)
        out = 0.75 * foot + rng.uniform(-0.2, 0.2)
        if i % 6 == 3:
            high_ = rng.uniform(1.6, 1.95)
            path = np.array([[foot * 0.6 + 0.12 * out * t ** 2, high_ * t] for t in np.linspace(0, 1, 14)])
            bunch.tapered(path, lambda t: 0.0055 * (1 - 0.4 * t), lambda t: ramp(np.array(t), "#6f7f3a", "#8a9148") * light)
            top = path[-1]
            bunch.tapered([top + [0, 0.02 + 0.17 * t] for t in np.linspace(0, 1, 9)], lambda t: 0.0145 * (1 - (2 * abs(t - 0.5)) ** 8 * 0.8),
                          lambda t: linear("#5b371f") * light * (0.9 + 0.2 * t))
            bunch.tapered([top + [0, 0.19 + 0.09 * t] for t in np.linspace(0, 1, 4)], lambda t: 0.0035 * (1 - 0.7 * t), lambda t: linear("#a08a58") * light)
            continue
        bends = rng.uniform(0.05, 0.3) if rng.random() < 0.75 else rng.uniform(0.4, 0.75)
        path = [[foot + tall * (0.16 * out * t + bends * np.sign(out + 1e-3) * t ** 3), tall * (t - 0.55 * bends * t ** 4)] for t in np.linspace(0, 1, 14)]
        dry = rng.random() < 0.12
        colors = ("#7d6840", "#ab9262", "#c4ad78") if dry else ("#3f5f33", "#567d3c", "#86a04e")
        bunch.tapered(path, lambda t: 0.0105 * (1 - t ** 3) + 0.0008, lambda t: ramp(np.array(t), *colors) * light * (0.55 + 0.45 * min(t / 0.4, 1)))
    return bunch.picture()


MAKERS = {"blade": blade, "blade_dry": blade, "reed_stalk": reed_stalk, "head": head, "petal": petal, "fall": petal, "star_petal": petal, "lily_petal": petal,
          "mallow_leaf": mallow_leaf, "plume": plume, "pad_a": pad, "pad_b": pad, "pad_c": pad, "reeds_a": reeds, "reeds_b": reeds, "bulrushes": bulrushes}


def make():
    sheet = np.zeros((SIDE, SIDE, 4))
    for cell, (x, y, wide, high) in CELLS.items():
        rgb, alpha = MAKERS[cell](cell)
        alpha = np.asarray(alpha, float)
        solid = alpha > 0.5
        if cell not in BUNCH and cell != "plume":
            rgb = np.where(solid[..., None], rgb, rgb[solid].mean(axis=0))
        sheet[y:y + high, x:x + wide] = np.dstack([np.clip(rgb, 0, 1) ** (1 / 2.2), np.clip(alpha, 0, 1)])
        print(f"{PROG}: {cell}, {solid.mean():.0%} of its cell", flush=True)
    scans.save(sheet, OUT, quality=90, alpha_quality=100)
    scans.write_import(OUT, {"compress/mode": 2, "mipmaps/preserve_alpha_test_coverage": True, "mipmaps/alpha_test_threshold": 0.5})


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the texture of the water plants.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    if manifest.select(PROG, {"water_plants": [OUT]}, args):
        make()
        manifest.record([OUT], asset_manifest.tool_path(__file__), {"source": f"https://ambientcg.com/a/{IVY}", "licence": "CC0"})


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Makes the one texture of the small plants of the woods (#409; docs/design/trees-and-foliage.md, "The undergrowth"),
assets/plants/textures/plants.webp, out of CC0 scans.

    tools/generate_plant_textures.py            # when it is missing or draft
    godot --headless --import

All plants share it, so that they are one material. Where what is on it is in CELLS, which tools/generate_plants.gd has too:

- the fronds of ferns: each is drawn out of dozens of scanned ones of a sword fern, which stand on both sides of a stalk as
  the leaflets of a wood fern do;
- single leaves of the nettle, the foxglove and the primrose, from scans, with holes and veins as they are;
- what no scan is needed for: the long leaf of a bluebell, a stalk, a petal, and the spotted mouth of a foxglove's bell. The petal and the
  bell are nearly white: a flower's colour comes from its mesh.

It needs numpy and Pillow. Rules for --only, --all, --force and the manifest: tools/blender/asset_manifest.py.
"""

import argparse
import os
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "tools"))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import asset_manifest  # noqa: E402
import generate_grounds as grounds  # noqa: E402
import generate_tree_scans as scans  # noqa: E402

PROG = "generate_plant_textures.py"
OUT = "res://assets/plants/textures/plants.webp"
SIDE = 2048
# Name -> x, y, width and height in pixels. As CELLS in tools/generate_plants.gd.
CELLS = {
    "fern_a": (0, 0, 448, 1408), "fern_b": (448, 0, 448, 1408), "fern_c": (896, 0, 448, 1408),
    "nettle_a": (1344, 0, 352, 384), "nettle_b": (1696, 0, 352, 384),
    "foxglove_a": (1344, 384, 352, 640), "foxglove_b": (1696, 384, 352, 640),
    "primrose_a": (1344, 1024, 352, 384), "primrose_b": (1696, 1024, 352, 384),
    "strap": (0, 1408, 128, 640), "stalk": (128, 1408, 64, 640), "petal": (256, 1408, 256, 256), "bell": (512, 1408, 256, 256),
}
MODELS = "https://dl.polyhaven.org/file/ph-assets/Models/"
# polyhaven.com/a/fern_02 and /nettle_plant, CC0, as their pages say (read on 2026-12-27): the SHA-256 of each file.
FILES = {
    "fern_02_diff_2k.jpg": "9ee18172170728050871772e2cd6d8d37b52f9138e61b49b04486623f9caf84b",
    "fern_02_alpha_2k.png": "f51eb9b8f9f4b25a882f8fe12d1ef53ba69448bac7e71396ec1f05b684e9ea75",
    "nettle_plant_diff_2k.jpg": "7baf0c5bf0695ddbba590baba686e284803244703959092526eb2bc226724351",
    "nettle_plant_alpha_2k.png": "0efece04fcc2780e7a13cd92ad3acd8eb7ad5f84fc4b66beb4402af06b229434",
}
SCANS = {
    "LeafSet003": "3b6b8a128c4809f9a924fb13f769a014c8258c25a19c77b2f658369363afc000",
    "LeafSet020": "353ede31323234e9689421fa6c1de171b8c137e6b0c4f1cc862e1b65cb7c0390",
}
# Where the whole fronds are in the scan, without what is torn at their feet, and the leaf of the nettle: left, top, right, bottom, and a place on it.
FRONDS = [((0.09, 0.11, 0.236, 0.74), (0.178, 0.5)), ((0.32, 0.025, 0.46, 0.72), (0.395, 0.5)), ((0.72, 0.11, 0.84, 0.76), (0.782, 0.4))]
NETTLE = ((0.375, 0.62, 0.59, 0.848), (0.485, 0.75))
# From darkest to lightest.
GREENS = {
    "fern_a": ("#29451a", "#4a7a2b", "#8fb050"), "fern_b": ("#274a20", "#437534", "#7fa850"), "fern_c": ("#3b5a1e", "#6a8c30", "#a9b654"),
    "nettle": ("#213d1c", "#3c6630", "#6f9350"), "foxglove": ("#34512c", "#5d8044", "#94ab6c"), "primrose": ("#3a5f22", "#6d9638", "#a9c264"),
}


def linear(color):
    return np.array([int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)]) ** 2.2


def green(light, name):
    """The colour of a leaf where it is so light, 1 on average."""
    dark, middle, pale = (linear(color) for color in GREENS[name])
    t = np.clip(light - 1, -1, 1)[..., None]
    return (middle + (pale - middle) * np.maximum(t, 0) + (dark - middle) * np.maximum(-t, 0)) * np.clip(light, 0.3, 2.0)[..., None] ** 0.35


def cut(model, box, inside):
    """What is in that box of the scan of a model, and hangs together with the place that is [inside] it: how light, and its alpha."""
    with Image.open(grounds.download(f"{MODELS}jpg/2k/{model}/{model}_diff_2k.jpg", f"{model}_diff_2k.jpg", FILES[f"{model}_diff_2k.jpg"])) as image:
        color = (np.asarray(image.convert("RGB")) / 255.0) ** 2.2
    with Image.open(grounds.download(f"{MODELS}png/2k/{model}/{model}_alpha_2k.png", f"{model}_alpha_2k.png", FILES[f"{model}_alpha_2k.png"])) as image:
        alpha = image.convert("L").point(lambda v: 255 if v > 127 else 0)
    side = alpha.size[0]
    x0, y0, x1, y1 = (int(v * side) for v in box)
    alpha = alpha.crop((x0, y0, x1, y1))
    if model == "nettle_plant":
        # Without the thin splinters that the scan has round it.
        thick = alpha.filter(ImageFilter.MinFilter(13)).filter(ImageFilter.MaxFilter(17))
        alpha = ImageChops.darker(alpha, thick)
    ImageDraw.floodfill(alpha, (int(inside[0] * side) - x0, int(inside[1] * side) - y0), 128)
    solid = np.asarray(alpha) == 128
    light = color[y0:y1, x0:x1] @ scans.GREY
    # The scan has the shade of the plant in it.
    light = light / np.maximum(scans.soft(np.where(solid, light, light[solid].mean()), 24), 0.01)
    return trimmed(light, solid)


def trimmed(light, solid):
    rows, columns = (np.flatnonzero(solid.any(axis=k)) for k in (1, 0))
    box = np.s_[rows[0]:rows[-1] + 1, columns[0]:columns[-1] + 1]
    light, solid = light[box], solid[box]
    return np.dstack([np.where(solid, light / light[solid].mean(), 1.0), solid]).astype(np.float32)


def frond(cell, seed):
    """A frond that stands on the lower edge of its cell and fills it: a stalk with leaflets, each a scanned frond."""
    wide, high = CELLS[cell][2:]
    before, scans.CELL = scans.CELL, high
    rng = np.random.default_rng([409, seed])
    look = dict(metres=1.0, wide=1.5, droop=(-6, 22), fold=(0, 16), color=GREENS[cell], tilt=0.22, twig=[0.24, 0.27, 0.1])
    cluster = scans.Cluster(look, [cut("fern_02", *one) for one in FRONDS], rng)
    t = np.linspace(0, 1, 40)
    path = np.column_stack([0.012 * np.sin(t * 3 + seed), t * 0.985, np.zeros(40)])
    cluster.stem(path, 0.0055, 0.0008)
    at, sided = 0.11, 1
    while at < 0.975:
        # Longest a third up, short at the foot, and a point at the end.
        long = 0.15 * np.clip((at - 0.03) / 0.27, 0.25, 1) ** 0.7 * np.clip((1.0 - at) / 0.62, 0, 1) ** 0.8 * rng.uniform(0.9, 1.06)
        base = np.array([np.interp(at, path[:, 1], path[:, 0]), at, 0.0])
        rise = np.radians(rng.normal(14 + 26 * at, 3.5))
        if long > 0.012 and rng.random() > 0.02:
            cluster.leaf(base, np.array([sided * np.cos(rise), np.sin(rise), 0.0]), long)
        sided = -sided
        at += 0.0125 * (1.25 - 0.6 * at)
    rgb, alpha, _ = cluster.picture()
    scans.CELL = before
    left = (high - wide) // 2
    return rgb[:, left:left + wide], alpha[:, left:left + wide]


def leaf(cell, light):
    """A scanned leaf that fills its cell, but for an edge."""
    wide, high = CELLS[cell][2:]
    edge = 6
    small = np.asarray(Image.fromarray(light[..., 0]).resize((wide - 2 * edge, high - edge), Image.LANCZOS))
    solid = np.asarray(Image.fromarray(light[..., 1]).resize((wide - 2 * edge, high - edge), Image.BILINEAR))
    fill = np.pad(small, ((edge, 0), (edge, edge)), mode="edge")
    return green(np.clip(fill, 0.2, 2.5) ** 1.5, cell.split("_")[0]), np.pad(solid, ((edge, 0), (edge, edge)))


def drawn(cell):
    """What needs no scan."""
    wide, high = CELLS[cell][2:]
    rng = np.random.default_rng(7)
    y, x = np.mgrid[0:high, 0:wide]
    x, y = (x + 0.5) / wide * 2 - 1, 1 - (y + 0.5) / high
    solid = np.ones((high, wide))
    streaks = scans.soft(np.repeat(rng.normal(0, 1, (1, wide)), high, axis=0), 1.5)
    if cell == "strap":
        light = 1.0 + 0.22 * streaks + 0.35 * np.exp(-(x / 0.08) ** 2) + 0.35 * (y - 0.5)
        solid = np.abs(x) < 0.9 * np.minimum(1.0, (1.0 - y) / 0.35) ** 0.6 * (0.75 + 0.25 * np.minimum(y / 0.3, 1))
        rgb = np.array([0.10, 0.23, 0.055]) * np.clip(light, 0.3, 2)[..., None]
    elif cell == "stalk":
        rgb = np.array([0.17, 0.25, 0.09]) * np.clip(1.0 + 0.2 * streaks - 0.45 * np.abs(x) ** 2, 0.3, 2)[..., None]
    elif cell == "petal":
        # From its foot, below, to its rim, with fine veins that run out.
        veins = np.sin(np.arctan2(x, y + 0.35) * 34) * 0.5 + 0.5
        light = 0.72 + 0.28 * y - 0.13 * veins * (1 - 0.5 * y)
        across = np.sqrt(np.clip(1 - ((y - 0.6) / 0.4) ** 2, 0, 1))
        half = np.where(y < 0.6, 0.18 + 0.78 * np.sin(np.clip(y / 0.6, 0, 1) * np.pi / 2) ** 1.4, 0.96 * across)
        # A notch in the rim.
        half = np.where((y > 0.9) & (np.abs(x) < (y - 0.9) * 1.6), 0, half)
        solid = np.abs(x) < half
        rgb = np.clip(light, 0, 1)[..., None] * np.ones(3)
    else:
        # Round the bell from left to right, its mouth above: pale with dark spots within, near the mouth.
        light = 0.80 + 0.2 * y - 0.06 * (np.sin(x * 40) * 0.5 + 0.5)
        rgb = np.clip(light, 0, 1)[..., None] * np.ones(3)
        for _ in range(26):
            cx, cy, r = rng.uniform(-0.45, 0.45), rng.uniform(0.35, 0.92), rng.uniform(0.02, 0.05)
            away = np.hypot(x - cx, (y - cy) * 2) / (2 * r)
            ring = np.clip(1.6 - away, 0, 1)[..., None]
            rgb = rgb * (1 - ring) + ring * np.where(away[..., None] < 0.8, 0.12, 1.0) * np.ones(3)
    return rgb, solid.astype(np.float64)


def make():
    sheet = np.zeros((SIDE, SIDE, 4))
    leaves = {"nettle": [cut("nettle_plant", *NETTLE)]}
    # Where two leaves of each are: left, top, right, bottom.
    for name, scan, boxes in (("foxglove", "LeafSet003", [(0, 0.5, 0.5, 1), (0.5, 0.5, 1, 1)]), ("primrose", "LeafSet020", [(0.57, 0, 0.77, 0.86), (0.79, 0, 1, 0.86)])):
        scans.SCANS[scan] = SCANS[scan]
        light, solid = scans.picture(scan, "Color") ** 2.2 @ scans.GREY, scans.picture(scan, "Opacity")[..., 0] > 0.5
        high, wide = solid.shape
        leaves[name] = []
        for x0, y0, x1, y1 in boxes:
            box = np.s_[int(y0 * high):int(y1 * high), int(x0 * wide):int(x1 * wide)]
            # No specks: only what is in the middle.
            some = solid[box] & (np.abs(np.arange(solid[box].shape[1]) / solid[box].shape[1] - 0.5) < 0.47)
            leaves[name].append(trimmed(light[box], some))
    for number, (cell, (x, y, wide, high)) in enumerate(CELLS.items()):
        kind = cell.split("_")[0]
        if kind == "fern":
            rgb, alpha = frond(cell, number)
        elif kind in leaves:
            of_kind = leaves[kind]
            light = of_kind[number % len(of_kind)]
            rgb, alpha = leaf(cell, light[:, ::-1] if number % 2 else light)
        else:
            rgb, alpha = drawn(cell)
        solid = alpha > 0.5
        rgb = np.where(solid[..., None], rgb, rgb[solid].mean(axis=0))
        sheet[y:y + high, x:x + wide] = np.dstack([np.clip(rgb, 0, 1) ** (1 / 2.2), np.clip(alpha, 0, 1)])
        print(f"{PROG}: {cell}, {solid.mean():.0%} of its cell", flush=True)
    scans.save(sheet, OUT, quality=90, alpha_quality=100)
    scans.write_import(OUT, {"compress/mode": 2, "mipmaps/preserve_alpha_test_coverage": True, "mipmaps/alpha_test_threshold": 0.5})


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the texture of the small plants of the woods from CC0 scans.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    os.makedirs(os.path.dirname(asset_manifest.abs_path(OUT)), exist_ok=True)
    if manifest.select(PROG, {"plants": [OUT]}, args):
        make()
        source = ", ".join([*(f"https://polyhaven.com/a/{model}" for model in ("fern_02", "nettle_plant")), *(f"https://ambientcg.com/a/{scan}" for scan in SCANS)])
        manifest.record([OUT], asset_manifest.tool_path(__file__), {"source": source, "licence": "CC0"})


if __name__ == "__main__":
    main()

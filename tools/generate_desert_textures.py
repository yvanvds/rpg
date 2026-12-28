#!/usr/bin/env python3
"""Makes the textures of the plants, the trees and the bones of the Ochre Waste (#415; docs/design/trees-and-foliage.md, "Cacti and other plants of the desert"), in
assets/wonders/textures/, out of CC0 scans of Poly Haven and ambientCG.

    tools/generate_desert_textures.py               # those that are missing or draft
    tools/generate_desert_textures.py --only fronds
    godot --headless --import

- <name>_albedo.webp of each scan in SCANS: the colours of a plant that was scanned whole, whose mesh tools/desert_shapes.gd takes from the same scan, and of the wood of a
  dead quiver tree and the bark of a palm, with their <name>_normal.webp;
- desert_leaves.webp: what desert_shapes.gd cuts leaves out of, by CELLS, which is there too: one half of a palm frond, green and dry, and tufts of dry grass and of sunthread,
  which this draws; and two twigs of the thorn tree with their thorns, of scanned leaflets.

The files of a scan are downloaded once, to the cache of tools/generate_grounds.py, and checked against their SHA-256: what is downloaded for the meshes too. It needs numpy
and Pillow. Rules for --only, --all, --force and the manifest: tools/blender/asset_manifest.py.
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
import generate_fallen_scans as fallen  # noqa: E402
import generate_grounds as grounds  # noqa: E402
import generate_tree_scans as scans  # noqa: E402

PROG = "generate_desert_textures.py"
OUT = "res://assets/wonders/textures/"
URL = "https://dl.polyhaven.org/file/ph-assets/"
# Of each scan (polyhaven.com/a/<scan>, all CC0, as their pages say; read on 2026-12-28) the SHA-256 of the files that are used: its colours, its normals, where there is a leaf,
# and of a model its .gltf and its .bin.
SCANS = {
    "rooibos": ("wild_rooibos_bush", {"diff": "d963cdaf769bc39bb57295d518b37cd9456168cf5e3b82fd59f58c98d3faf596", "alpha": "6a9fcd7a62aab1366b0ae50273c4a638591e932049a647ccadce6687ce657b72", "gltf": "7f3fb17e4606e33d0bc4239c4901c9610b4bd17fe26b6780ba11ab4493f25d29", "bin": "7a3471b4d110fe9927f4a200191eae86fa3c0a08f8e8e797d22e94a1703322e1"}),
    "gazania": ("flower_gazania", {"diff": "9d3022ebe7bfe0493a3e46aad87ea4746ea51df8c8b3e19294f1bb718a3147bb", "alpha": "b6e4db1c4925217bfbb7da0c030f88acb15cc28fbfbf977a585f6b35fb2cf711", "gltf": "73c7f4094f2ad78ddfbe6373f8372ddb736a5d9fc6485db08ae32301edc95a24", "bin": "a3864c51fce2dacb01629a0c364730e5988ac5a7a937acc0e2635c946d786797"}),
    "quiver": ("dead_quiver_trunk", {"diff": "53015f7dc3cc9a5ad360439b63c72d90402314201255495684bf6a6499aef7e0", "nor_gl": "b3d987eba87112005529664455a82809da2325420021d494832dd8ba860eb62c", "gltf": "c130bce552d608057143e7f131f36e9c4e06a9b780947c85d4e5eb1cacfedbaf", "bin": "2f2a74458c071801cde2287970a396d503ffe0ebf4dedc3c5f3b39024186c00a"}),
    "palm_bark": ("palm_tree_bark", {"diff": "38da1d987ea88af120cedd66ad7d2f26ea3351d23c061e7d22bebc37ed22d9ef", "nor_gl": "37fb300d7db0b3c6de701d533c6fdf0ec7a1028f244813eee63c9a63a867257d"}),
}
LIGHTER = {"rooibos": 2.2}  # It dried out.
LEAVES = "desert_leaves"
SIDE = 2048
# Name -> x, y, width and height in pixels. As CELLS in tools/desert_shapes.gd.
CELLS = {"frond": (0, 0, 512, 1536), "frond_dry": (512, 0, 512, 1536), "grass": (0, 1536, 512, 512), "sunthread": (512, 1536, 512, 512),
         "thorn_a": (1024, 0, 1024, 1024), "thorn_b": (1024, 1024, 1024, 1024)}
# Half a frond, in metres: from its stalk out, and along it.
FROND = (0.62, 3.2)
# As LEAVES of generate_tree_scans.py: a twig of the thorn tree.
TWIG = dict(metres=0.9, long=(0.07, 0.115), wide=2.1, shoots=9, angle=(36, 68), apart=0.03, bunch=3, droop=(-10, 30), fold=(0, 25), color=["#3b4a22", "#6a7a3a", "#a5ab62"],
            twig=[0.23, 0.17, 0.12], leaflets=(5, 7), leaflet=0.26, pairs_over=0.8, tilt=0.7, whole=True)
THORNS = 90


def fetch(name):
    """The files of a scan in the cache, by their kind. The model has the names by which tools/generate_fallen.gd finds it."""
    scan, digests = SCANS[name]
    of = "Models" if "gltf" in digests else "Textures"
    places = {kind: (f"{of}/{'png' if kind == 'alpha' else 'jpg'}/1k/{scan}/{scan}_{kind}_1k.{'png' if kind == 'alpha' else 'jpg'}",) * 2 for kind in ("diff", "nor_gl", "alpha")}
    places |= {"gltf": (f"{of}/gltf/1k/{scan}/{scan}_1k.gltf", f"{scan}.gltf"), "bin": (f"{of}/gltf/8k/{scan}/{scan}.bin", f"{scan}.bin")}
    return {kind: grounds.download(URL + places[kind][0], os.path.basename(places[kind][1]), digest) for kind, digest in digests.items()}


def files(name):
    if name == LEAVES:
        return [f"{OUT}{LEAVES}.webp"]
    return [f"{OUT}{name}_{kind}.webp" for kind in (("albedo", "normal") if "nor_gl" in SCANS[name][1] else ("albedo",))]


def spread(colours, alpha):
    """[colours] with those of the leaves in the clear places between them too: in the small levels of the texture these are mixed, and a scan has black there."""
    levels = [(colours * alpha[..., None], alpha)]
    while levels[-1][1].shape[0] > 1:
        side = levels[-1][1].shape[0] // 2
        levels.append(tuple(some.reshape(side, 2, side, 2, *some.shape[2:]).mean(axis=(1, 3)) for some in levels[-1]))
    found = None
    for some, much in reversed(levels):
        own = some / np.maximum(much, 1e-6)[..., None]
        found = own if found is None else np.where((much > 0.02)[..., None], own, found.repeat(2, axis=0).repeat(2, axis=1))
    return np.where((alpha > 0.5)[..., None], colours, found)


def of_scan(name):
    found = fetch(name)
    colours = Image.open(found["diff"]).convert("RGB")
    params = {"compress/mode": 2}
    if "alpha" in found:
        alpha = Image.open(found["alpha"]).convert("L")
        lit = spread((np.asarray(colours) / 255.0) ** 2.2 * LIGHTER.get(name, 1.0), np.asarray(alpha) / 255.0)
        colours = Image.fromarray((np.clip(lit, 0, 1) ** (1 / 2.2) * 255).round().astype(np.uint8))
        colours.putalpha(alpha)
        params |= {"mipmaps/preserve_alpha_test_coverage": True, "mipmaps/alpha_test_threshold": 0.45}
    for res, picture, more in zip(files(name), (colours, Image.open(found["nor_gl"]).convert("RGB") if "nor_gl" in found else None), (params, {"compress/normal_map": 1})):
        picture.save(asset_manifest.abs_path(res), quality=86, method=6)
        fallen.write_import(res, more)


# -- What is drawn ---------------------------------------------------------------

class Sheet:
    """A cell of so many pixels that shows so many metres, its foot below; what is drawn later lies before what is there."""

    def __init__(self, wide, high, metres):
        self.wide, self.high, self.scale = wide * 2, high * 2, (2 * wide / metres[0], 2 * high / metres[1])
        self.rgb, self.alpha = np.zeros((self.high, self.wide, 3)), np.zeros((self.high, self.wide))

    def blade(self, points, widths, color, ridge=0.3):
        """A blade along [points] (metres, right and up), so wide at each; its middle is lighter."""
        points, widths = np.asarray(points, float), np.asarray(widths, float)
        steps = max(int(np.hypot(*(np.diff(points, axis=0) * self.scale).T).sum() * 1.5), 2)
        t = np.linspace(0, len(points) - 1, steps)
        x, y, w = (np.interp(t, np.arange(len(points)), values) for values in (points[:, 0], points[:, 1], widths))
        dx, dy = np.gradient(x), np.gradient(y)
        long = np.maximum(np.hypot(dx, dy), 1e-9)
        for across in np.linspace(-1, 1, max(int(widths.max() * max(self.scale) * 1.6), 5)):
            column = np.floor((x - dy / long * w * across / 2) * self.scale[0]).astype(int)
            row = self.high - 1 - np.floor((y + dx / long * w * across / 2) * self.scale[1]).astype(int)
            here = (column >= 0) & (column < self.wide) & (row >= 0) & (row < self.high)
            along = np.linspace(0.75, 1.15, steps)
            self.rgb[row[here], column[here]] = (np.asarray(color) * ((1.0 + ridge * (1 - 2 * abs(across)) + 0.12 * across) * along)[:, None])[here]
            self.alpha[row[here], column[here]] = 1.0

    def done(self):
        small = lambda values: values.reshape(self.high // 2, 2, self.wide // 2, 2, -1).mean(axis=(1, 3))
        alpha = small(self.alpha[..., None])
        return small(self.rgb * self.alpha[..., None]) / np.maximum(alpha, 1e-6), alpha[..., 0]


def hexes(*colors):
    return [np.array([int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]) ** 2.2 for c in colors]


def frond(dry):
    wide, high = CELLS["frond"][2:]
    sheet, rng = Sheet(wide, high, FROND), np.random.default_rng([415, int(dry)])
    colors = hexes("#7d6238", "#a88a55", "#c9ad78") if dry else hexes("#4b5f38", "#71855a", "#9dab78")
    count = 60 if dry else 78
    for i in range(count):
        t = (i + 0.5) / count
        foot = 0.12 + t * (FROND[1] - 0.42)
        # Shorter at the foot, where they are thorns, and at its end; they point ahead, more towards the end.
        long = 0.56 * min(1.0, 0.25 + 3.4 * t) * (1.0 - 0.55 * t ** 3) * rng.uniform(0.86, 1.05)
        rise = np.radians(rng.normal(28 + 34 * t, 7 if dry else 3.5))
        bends = rng.normal(-0.12 if dry else -0.05, 0.06) * long
        s = np.linspace(0, 1, 7)
        points = np.column_stack([s * long * np.cos(rise), foot + s * long * np.sin(rise) + bends * s * s])
        color = colors[int(rng.integers(3))] * rng.uniform(0.8, 1.15)
        sheet.blade(points, 0.030 * (0.55 + 0.6 * np.minimum(s * 4, 1)) * (1.02 - s ** 1.6), color)
        if not dry and rng.random() < 0.35:
            sheet.blade(points[-2:], [0.016, 0.004], hexes("#a88f56")[0])
    sheet.blade([[0.012, 0.0], [0.010, FROND[1] * 0.55], [0.005, FROND[1] * 0.99]], [0.055, 0.032, 0.012], hexes("#a89a5c" if not dry else "#94754a")[0])
    return sheet.done()


def grass():
    wide, high = CELLS["grass"][2:]
    sheet, rng = Sheet(wide, high, (0.7, 0.7)), np.random.default_rng(4153)
    for i in range(95):
        lean, long = rng.normal(0, 0.42), rng.uniform(0.28, 0.66)
        s = np.linspace(0, 1, 9)
        foot = 0.35 + rng.normal(0, 0.035)
        points = np.column_stack([foot + long * lean * s ** 1.6, long * s * (1 - 0.22 * abs(lean) * s)])
        color = hexes("#8a7a45", "#b7a063", "#d8c58a", "#77763f")[int(rng.integers(4))] * rng.uniform(0.85, 1.1)
        sheet.blade(points, 0.008 * (1.05 - s ** 2), color)
        if rng.random() < 0.3:
            sheet.blade(points[-3:], [0.006, 0.016, 0.004], hexes("#d9c793")[0])
    return sheet.done()


def sunthread():
    """Threads as fine as hair, golden, that part and end in a small bright bead."""
    wide, high = CELLS["sunthread"][2:]
    sheet, rng = Sheet(wide, high, (0.6, 0.6)), np.random.default_rng(4154)
    for i in range(120):
        lean, long = rng.normal(0, 0.34), rng.uniform(0.24, 0.52)
        s = np.linspace(0, 1, 10)
        points = np.column_stack([0.3 + rng.normal(0, 0.022) + long * lean * s ** 1.3 + 0.012 * np.sin(5 * s + i), long * s * (1 - 0.3 * lean * lean * s)])
        color = hexes("#c98f14", "#e8b52a", "#f6d65e", "#a8841f")[int(rng.integers(4))]
        sheet.blade(points, 0.0056 * (1.1 - 0.5 * s), color, 0.15)
        tip = points[-1]
        sheet.blade([tip + [0.0, more] for more in (-0.007, -0.003, 0.003, 0.007)], [0.002, 0.012, 0.011, 0.002], hexes("#ffe98a")[0], 0.1)
    return sheet.done()


def twig(number):
    """A twig of the thorn tree, seen from above, with leaflets of a scanned rowan and pale thorns two by two."""
    scans.CELL = CELLS["thorn_a"][2]
    cluster = scans.Cluster(TWIG, scans.scanned_leaves("LeafSet013"), np.random.default_rng([4155, number]))
    cluster.grow()
    rng, thorn = np.random.default_rng([4156, number]), np.array([0.62, 0.56, 0.44])
    cluster.twig, places = thorn, [bud[0] for bud in cluster.buds]
    for i in rng.permutation(len(places))[:THORNS]:
        turn = rng.uniform(0, 2 * np.pi)
        for sided in (0.0, 2.2):
            way = np.array([np.cos(turn + sided), np.sin(turn + sided), 0.5])
            cluster.count += 1
            cluster.stem(np.array([places[i] + [0, 0, 0.02], places[i] + [0, 0, 0.02] + way * rng.uniform(0.03, 0.05)]), 0.0022, 0.0006)
    rgb, alpha, _ = cluster.picture()
    return rgb, alpha


def leaves():
    sheet = np.zeros((SIDE, SIDE, 4))
    made = {"frond": lambda: frond(False), "frond_dry": lambda: frond(True), "grass": grass, "sunthread": sunthread, "thorn_a": lambda: twig(0), "thorn_b": lambda: twig(1)}
    for cell, (x, y, wide, high) in CELLS.items():
        rgb, alpha = made[cell]()
        solid = alpha > 0.5
        rgb = np.where((alpha > 0.02)[..., None], rgb, rgb[solid].mean(axis=0))
        sheet[y:y + high, x:x + wide] = np.dstack([np.clip(rgb, 0, 1) ** (1 / 2.2), np.clip(alpha, 0, 1)])
        print(f"{PROG}: {cell}, {solid.mean():.0%} of its cell", flush=True)
    res, = files(LEAVES)
    scans.save(sheet, res, quality=88, alpha_quality=100)
    scans.write_import(res, {"compress/mode": 2, "mipmaps/preserve_alpha_test_coverage": True, "mipmaps/alpha_test_threshold": 0.45})


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the textures of the plants, the trees and the bones of the desert from CC0 scans.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {name: files(name) for name in [*SCANS, LEAVES]}
    os.makedirs(asset_manifest.abs_path(OUT), exist_ok=True)
    for name in manifest.select(PROG, owned, args):
        leaves() if name == LEAVES else of_scan(name)
        source = "https://ambientcg.com/a/LeafSet013" if name == LEAVES else "https://polyhaven.com/a/" + SCANS[name][0]
        manifest.record(owned[name], asset_manifest.tool_path(__file__), {"source": source, "licence": "CC0"})
        print(f"{PROG}: made {name}", flush=True)


if __name__ == "__main__":
    main()

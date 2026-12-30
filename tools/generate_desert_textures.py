#!/usr/bin/env python3
"""Makes the textures of the plants, the trees and the bones of the Ochre Waste (#415; docs/design/trees-and-foliage.md, "Cacti and other plants of the desert"), in
assets/wonders/textures/, out of CC0 scans of Poly Haven and ambientCG.

    tools/generate_desert_textures.py               # those that are missing or draft
    tools/generate_desert_textures.py --only fronds
    godot --headless --import

- <name>_albedo.webp of each scan in SCANS: the colours of a plant that was scanned whole, whose mesh tools/desert_shapes.gd takes from the same scan, and of the wood of a
  dead quiver tree and the bark of a palm, with their <name>_normal.webp;
- desert_leaves.webp: what desert_shapes.gd cuts leaves out of, by CELLS, which is there too: one half of a palm frond, green and dry, and tufts of dry grass and of sunthread,
  which this draws; and two twigs of the thorn tree with their thorns, of scanned leaflets;
- fire_noise.webp: three clouds of noise that repeat, one in each colour, from which scenes/world/bush_fire.gdshader makes the flames of the burning bush (#459);
- garden_leaves.webp: what grows in the gardens by the water there (#450), all of it drawn: leaves of chard, of lettuce and of a melon, tufts of onions, dill, sage and lavender, and
  twigs of a bean, a fig and a pomegranate. GARDEN_CELLS is in tools/garden_shapes.gd too.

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
GARDEN = "garden_leaves"
FIRE = "fire_noise"
GARDEN_CELLS = {"fig": (0, 0, 1024, 1024), "pomegranate": (1024, 0, 1024, 1024), "chard": (0, 1024, 512, 512), "lettuce": (512, 1024, 512, 512), "melon": (1024, 1024, 512, 512),
                "bean": (1536, 1024, 512, 512), "onion": (0, 1536, 512, 512), "dill": (512, 1536, 512, 512), "sage": (1024, 1536, 512, 512), "lavender": (1536, 1536, 512, 512)}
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
    if name in (LEAVES, GARDEN, FIRE):
        return [f"{OUT}{name}.webp"]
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

    def leaf(self, foot, turn, long, reaches, veins, color, light=1.0):
        """A leaf that lies flat, from its [foot] (metres) on, [turn] radians from upwards to the right; [reaches](angles) is how far its edge is from its middle in parts of [long], as
        seen from there, and [veins] are the angles of its veins. Its middle is where they meet."""
        c, s = np.cos(turn), np.sin(turn)
        reach = 1.05 * long
        x0, x1 = (int(np.clip((foot[0] + sided * reach) * self.scale[0], 0, self.wide)) for sided in (-1, 1))
        y0, y1 = (int(np.clip(self.high - (foot[1] + sided * reach) * self.scale[1], 0, self.high)) for sided in (1, -1))
        if x1 <= x0 or y1 <= y0:
            return
        x, y = np.meshgrid((np.arange(x0, x1) + 0.5) / self.scale[0] - foot[0], (self.high - np.arange(y0, y1) - 0.5) / self.scale[1] - foot[1])
        ahead, aside = (x * s + y * c) / long, (x * c - y * s) / long
        away, angle = np.hypot(ahead, aside), np.arctan2(aside, ahead)
        edge = np.asarray(reaches(angle), float)
        inside = away < edge
        near = np.min([np.where(np.cos(angle - vein) > 0, np.abs(np.sin(angle - vein)) * away, 1.0) for vein in veins], axis=0)
        side_veins = 0.5 + 0.5 * np.cos(2 * np.pi * (away * 7.0 - near * 6.0))
        shade = 1.0 + 0.42 * np.exp(-(near / 0.017) ** 2) + 0.10 * side_veins - 0.10 * np.exp(-(near / 0.09) ** 2) + 0.08 * np.sign(aside) + 0.12 * smooth(edge - away, 0.05, 0.0)
        here = np.s_[y0:y1, x0:x1]
        self.rgb[here] = np.where(inside[..., None], np.asarray(color) * (light * shade)[..., None], self.rgb[here])
        self.alpha[here] = np.where(inside, 1.0, self.alpha[here])

    def done(self):
        small = lambda values: values.reshape(self.high // 2, 2, self.wide // 2, 2, -1).mean(axis=(1, 3))
        alpha = small(self.alpha[..., None])
        return small(self.rgb * self.alpha[..., None]) / np.maximum(alpha, 1e-6), alpha[..., 0]


def hexes(*colors):
    return [np.array([int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]) ** 2.2 for c in colors]


def smooth(values, start, end):
    t = np.clip((values - start) / (end - start), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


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


# -- What grows in the gardens (#450) ------------------------------------------------

def long_leaf(wide, blunt=1.0, waves=0.0, count=9):
    """The edge of a leaf that is [wide] for its length, whose middle is its foot: as Sheet.leaf() wants it."""
    t = np.linspace(0.0, 1.0, 200)
    half = wide * np.sin(np.pi * t ** blunt) ** 0.75 * (1.0 + waves * np.sin(2 * np.pi * count * t))
    angles, away = np.arctan2(half, np.maximum(t, 1e-4)), np.hypot(half, t)
    # Of a place that is seen from its foot at an angle the farthest that is still in it.
    grid = np.linspace(0.0, np.pi, 181)
    far = np.array([away[(angles >= angle)].max(initial=0.0) for angle in grid])
    return lambda angle: np.interp(np.abs(angle), grid, far)


def lobed(lobes, sharp, between=0.0, ragged=0.0):
    """One with [lobes], pairs of an angle and a length; [sharp] is how narrow they are."""
    def reaches(angle):
        far = np.max([long * np.exp(-np.abs((angle - at) / sharp) ** 2.4) for at, long in lobes], axis=0)
        return np.maximum(far, between * (np.abs(angle) < 2.75)) * (1.0 + ragged * np.sin(angle * 23.0) + ragged * 0.6 * np.sin(angle * 41.0))
    return reaches


def one_leaf(kind):
    """A leaf on its stalk, that stands up."""
    rng = np.random.default_rng([450, len(kind)])
    sheet = Sheet(512, 512, (0.4, 0.4))
    if kind == "chard":
        stalk, green = hexes("#b8324a")[0], hexes("#3f6b2a")[0]
        sheet.leaf((0.2, 0.11), 0.0, 0.275, long_leaf(0.36, 0.85, 0.05, 11), [0.0, 0.5, -0.5, 0.95, -0.95], green)
        sheet.blade([[0.2, 0.0], [0.2, 0.12], [0.2, 0.33]], [0.032, 0.024, 0.005], stalk)
    elif kind == "lettuce":
        for i in range(5):
            sheet.leaf((0.2 + rng.normal(0, 0.012), 0.015 * i), 0.13 * (-1) ** i * (4 - i) / 2, 0.375 - 0.028 * i, long_leaf(0.4, 0.62, 0.07, 13), [0.0, 0.45, -0.45, 0.85, -0.85],
                       hexes("#5e8a35", "#79a344", "#93b957")[min(i // 2, 2)] * rng.uniform(0.92, 1.06))
        sheet.blade([[0.2, 0.0], [0.2, 0.2]], [0.04, 0.006], hexes("#c9d79a")[0])
    else:
        lobes = [(0.0, 0.80), (1.05, 0.72), (-1.05, 0.72), (2.05, 0.55), (-2.05, 0.55)]
        sheet.leaf((0.2, 0.16), 0.0, 0.235, lobed(lobes, 0.62, 0.42, 0.03), [at for at, _ in lobes], hexes("#517a35")[0])
        sheet.blade([[0.2, 0.0], [0.2, 0.16]], [0.012, 0.008], hexes("#8ea65b")[0])
    return sheet.done()


def tuft_of(kind):
    rng = np.random.default_rng([451, len(kind)])
    sheet = Sheet(512, 512, (0.6, 0.6))
    if kind == "onion":
        for _ in range(26):
            lean, long = rng.normal(0, 0.3), rng.uniform(0.3, 0.56)
            s = np.linspace(0, 1, 9)
            points = np.column_stack([0.3 + rng.normal(0, 0.018) + long * lean * s ** 1.8, long * s * (1 - 0.35 * lean * lean * s)])
            sheet.blade(points, 0.017 * np.minimum(1.0, 1.6 - 1.55 * s), hexes("#4d7a4a", "#6d9862", "#87ab72")[int(rng.integers(3))] * rng.uniform(0.85, 1.1), 0.4)
    elif kind == "dill":
        for _ in range(17):
            lean, long = rng.normal(0, 0.34), rng.uniform(0.3, 0.54)
            s = np.linspace(0, 1, 9)
            points = np.column_stack([0.3 + rng.normal(0, 0.02) + long * lean * s ** 1.4, long * s])
            color = hexes("#5f8a34", "#7fa748", "#99b95c")[int(rng.integers(3))]
            sheet.blade(points, 0.006 * (1.2 - s), color)
            for t in np.linspace(0.3, 1.0, 15):
                at = np.array([np.interp(t, s, points[:, 0]), np.interp(t, s, points[:, 1])])
                for sided in (-1, 1):
                    side = 0.085 * (1.15 - t) + 0.02
                    end = at + side * np.array([sided * 0.9, 0.55])
                    sheet.blade([at, end], [0.0045, 0.003], color * rng.uniform(0.85, 1.15))
                    for part in (0.35, 0.6, 0.85):
                        sheet.blade([at + part * (end - at), at + part * (end - at) + 0.36 * side * np.array([sided * 0.1, 1.0])], [0.004, 0.0025], color * rng.uniform(0.9, 1.2))
    elif kind == "sage":
        for i in range(24):
            lean, long = 0.42 * np.clip(rng.normal(), -1.7, 1.7), rng.uniform(0.2, 0.42)
            end = np.array([0.3 + long * np.sin(lean), long * np.cos(lean)])
            foot = np.array([0.3 + rng.normal(0, 0.02), 0.0])
            sheet.blade([foot, end], [0.008, 0.004], hexes("#7c7358")[0])
            for t in np.linspace(0.3, 1.0, 7):
                for sided in (-1, 1):
                    sheet.leaf(foot + t * (end - foot), lean + sided * rng.uniform(0.5, 1.1), rng.uniform(0.055, 0.085) * (1.25 - 0.45 * t), long_leaf(0.2), [0.0],
                               hexes("#7f9176", "#99a98c", "#b0bda0")[int(rng.integers(3))], rng.uniform(0.85, 1.1))
    else:
        for _ in range(34):
            lean, long = rng.normal(0, 0.36), rng.uniform(0.34, 0.57)
            s = np.linspace(0, 1, 7)
            points = np.column_stack([0.3 + rng.normal(0, 0.03) + long * lean * s ** 1.3, long * s * (1 - 0.2 * lean * lean)])
            sheet.blade(points, 0.0055 * (1.2 - 0.5 * s), hexes("#6f8461", "#8a9c78")[int(rng.integers(2))])
            for t in np.linspace(0.1, 0.45, 6):
                at = np.array([np.interp(t, s, points[:, 0]), np.interp(t, s, points[:, 1])])
                sheet.blade([at, at + [rng.choice([-1, 1]) * 0.03, 0.05]], [0.007, 0.002], hexes("#7c9068")[0])
            for t in np.linspace(0.68, 1.0, 9):
                at = np.array([np.interp(t, s, points[:, 0]), np.interp(t, s, points[:, 1])])
                sheet.blade([at - [0.009, 0.0], at + [0.0, 0.008], at + [0.009, 0.0]], [0.007, 0.014, 0.007], hexes("#6b55a8", "#8a73c4", "#a892d6")[int(rng.integers(3))])
    return sheet.done()


def garden_twig(kind):
    """A twig with its leaves, from its foot up."""
    rng = np.random.default_rng([452, len(kind)])
    side, metres = GARDEN_CELLS[kind][2], {"fig": 0.98, "pomegranate": 0.72, "bean": 0.56}[kind]
    sheet, middle = Sheet(side, side, (metres, metres)), metres / 2
    if kind == "fig":
        lobes = [(0.0, 1.0), (0.72, 0.86), (-0.72, 0.86), (1.6, 0.55), (-1.6, 0.55)]
        greens = hexes("#3c5f2b", "#4f7535", "#638a40")
        for i, (y, sided) in enumerate([(0.13, -1), (0.17, 1), (0.27, -1), (0.33, 1), (0.45, -1), (0.5, 1), (0.56, 0.1), (0.36, 0.25), (0.22, -0.2)]):
            turn = sided * rng.uniform(1.0, 1.35) * (1.0 - 0.4 * y / metres)
            foot = np.array([middle, y]) + 0.09 * np.array([np.sin(turn), np.cos(turn)])
            sheet.blade([[middle, y - 0.02], foot], [0.009, 0.006], hexes("#93a35c")[0])
            sheet.leaf(foot, turn, rng.uniform(0.25, 0.31), lobed(lobes, 0.33, 0.33, 0.012), [at for at, _ in lobes], greens[i % 3], rng.uniform(0.88, 1.1))
        sheet.blade([[middle, 0.0], [middle, 0.55]], [0.022, 0.008], hexes("#8a7f6b")[0])
    elif kind == "pomegranate":
        shoots = [(middle, 0.0, 0.0, 0.56)] + [(middle, y, sided * rng.uniform(0.6, 0.95), rng.uniform(0.2, 0.3)) for y, sided in zip(np.linspace(0.05, 0.42, 9), [-1, 1] * 5)]
        for x, y, turn, long in shoots[::-1]:
            way = np.array([np.sin(turn), np.cos(turn)])
            sheet.blade([[x, y], np.array([x, y]) + way * long], [0.008, 0.003], hexes("#8f6a4c")[0])
            for t in np.linspace(0.12, 1.0, int(long / 0.021)):
                for sided in (-1, 1):
                    young = t > 0.88 and rng.random() < 0.5
                    color = hexes("#b5653a")[0] if young else hexes("#3f6a2c", "#558237", "#6f9a45")[int(rng.integers(3))]
                    sheet.leaf(np.array([x, y]) + way * long * t, turn + sided * rng.uniform(0.45, 1.05), rng.uniform(0.05, 0.075), long_leaf(0.2), [0.0], color, rng.uniform(0.85, 1.15))
    else:
        for i, y in enumerate(np.linspace(0.03, 0.4, 8)):
            sided = -1 if i % 2 else 1
            for turn in (0.0, 1.15, -1.15):
                foot = np.array([middle + sided * 0.075, y + 0.045])
                sheet.leaf(foot, sided * 0.9 + turn, 0.105, long_leaf(0.4, 0.75), [0.0, 0.5, -0.5], hexes("#4a7431", "#5f8a3c", "#74a04a")[int(rng.integers(3))], rng.uniform(0.9, 1.08))
            sheet.blade([[middle, y], [middle + sided * 0.075, y + 0.045]], [0.005, 0.004], hexes("#8aa65a")[0])
        for at in ((0.14, 0.2), (0.36, 0.3), (0.2, 0.41)):
            for k in range(4):
                sheet.leaf((at[0] + 0.012 * (k % 2), at[1] + 0.018 * k), 0.9 * (-1) ** k, 0.03, long_leaf(0.5, 0.8), [0.0], hexes("#d2402f")[0], rng.uniform(0.9, 1.2))
        for x in (0.17, 0.3):
            sheet.blade([[x, 0.2], [x + 0.006, 0.12], [x - 0.004, 0.05]], [0.008, 0.014, 0.004], hexes("#86a94c")[0])
        sheet.blade([[middle, 0.0], [middle + 0.01, 0.2], [middle, 0.48]], [0.007, 0.006, 0.003], hexes("#86a05a")[0])
    return sheet.done()


def write_sheet(name, cells, made):
    sheet = np.zeros((SIDE, SIDE, 4))
    for cell, (x, y, wide, high) in cells.items():
        rgb, alpha = made(cell)
        solid = alpha > 0.5
        rgb = np.where((alpha > 0.02)[..., None], rgb, rgb[solid].mean(axis=0))
        sheet[y:y + high, x:x + wide] = np.dstack([np.clip(rgb, 0, 1) ** (1 / 2.2), np.clip(alpha, 0, 1)])
        print(f"{PROG}: {cell}, {solid.mean():.0%} of its cell", flush=True)
    res, = files(name)
    scans.save(sheet, res, quality=88, alpha_quality=100)
    scans.write_import(res, {"compress/mode": 2, "mipmaps/preserve_alpha_test_coverage": True, "mipmaps/alpha_test_threshold": 0.45})


def leaves():
    made = {"frond": lambda: frond(False), "frond_dry": lambda: frond(True), "grass": grass, "sunthread": sunthread, "thorn_a": lambda: twig(0), "thorn_b": lambda: twig(1)}
    write_sheet(LEAVES, CELLS, lambda cell: made[cell]())


def garden():
    write_sheet(GARDEN, GARDEN_CELLS, lambda cell: one_leaf(cell) if cell in ("chard", "lettuce", "melon") else tuft_of(cell) if cell in ("onion", "dill", "sage", "lavender") else garden_twig(cell))


def fire():
    """Noise in 256 x 256: broad billows, finer ones, and threads between cells as in burning gas."""
    side = 256
    y, x = np.mgrid[0:side, 0:side] / side
    chance = np.random.default_rng(459)

    def clouds(first, octaves):
        found = np.zeros((side, side))
        for octave in range(octaves):
            many = first << octave
            grid = chance.random((many, many))
            i, j = (x * many).astype(int), (y * many).astype(int)
            u, v = x * many % 1.0, y * many % 1.0
            u, v = u ** 3 * (u * (u * 6 - 15) + 10), v ** 3 * (v * (v * 6 - 15) + 10)
            right, below = (i + 1) % many, (j + 1) % many
            found += 0.52 ** octave * ((grid[j, i] * (1 - u) + grid[j, right] * u) * (1 - v) + (grid[below, i] * (1 - u) + grid[below, right] * u) * v)
        return found

    many = 7
    points = (np.stack(np.meshgrid(np.arange(many), np.arange(many)), axis=-1) + chance.random((many, many, 2))).reshape(-1, 2) / many
    away = np.stack([np.hypot((x - px + 0.5) % 1.0 - 0.5, (y - py + 0.5) % 1.0 - 0.5) for px, py in points])
    away.sort(axis=0)
    layers = [clouds(4, 4), clouds(9, 3), 1.0 - np.clip((away[1] - away[0]) * many, 0.0, 1.0) + 0.3 * clouds(8, 3)]
    # Each evenly shared out from 0 to 1.
    even = [np.argsort(np.argsort(layer, axis=None)).reshape(side, side) / (side * side - 1.0) for layer in layers]
    Image.fromarray(np.uint8(np.round(np.stack(even, axis=-1) * 255.0)), "RGB").save(asset_manifest.abs_path(f"{OUT}{FIRE}.webp"), lossless=True)


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the textures of the plants, the trees and the bones of the desert from CC0 scans.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {name: files(name) for name in [*SCANS, LEAVES, GARDEN, FIRE]}
    os.makedirs(asset_manifest.abs_path(OUT), exist_ok=True)
    for name in manifest.select(PROG, owned, args):
        {LEAVES: leaves, GARDEN: garden, FIRE: fire}.get(name, lambda: of_scan(name))()
        if name in (GARDEN, FIRE):
            manifest.record(owned[name], asset_manifest.tool_path(__file__))
            print(f"{PROG}: made {name}", flush=True)
            continue
        source = "https://ambientcg.com/a/LeafSet013" if name == LEAVES else "https://polyhaven.com/a/" + SCANS[name][0]
        manifest.record(owned[name], asset_manifest.tool_path(__file__), {"source": source, "licence": "CC0"})
        print(f"{PROG}: made {name}", flush=True)


if __name__ == "__main__":
    main()

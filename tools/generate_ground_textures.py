#!/usr/bin/env python3
"""Paints the textures of the continent's ground (#267;
docs/design/world-building.md, "The ground's textures") into assets/ground/, in
dabs of paint, with nothing but numbers: no photos and no AI, so they are ours.

    tools/generate_ground_textures.py                  # those that are missing or draft
    tools/generate_ground_textures.py --only rock      # one of them (repeatable)
    godot --headless --import

Each texture is two tiles of SIDE x SIDE pixels, as Terrain3D wants them:

- <name>_albedo.webp: the colour, and in the alpha channel the height, by which
  Terrain3D lets one texture show between the dabs of another;
- <name>_normal.webp: the normal (green is up), and in alpha the roughness.

And ground_textures.tres, the Terrain3DAssets with all of them: the number of a
texture in the regions' files (tools/worldgen/paint.py) is its place in there.

How: a picture is laid out for each (blades, stones, facets, drifts) as
colours and heights, and then painted over in dabs that take their colour from
it. Everything wraps round at the edges. The light is not painted in, only the
dark of the hollows, because Terrain3D turns the tiles.

It needs numpy and Pillow. Rules for --only, --all, --force and the manifest:
tools/blender/asset_manifest.py.
"""

import argparse
import multiprocessing
import os
import sys
import zlib

import numpy as np
from PIL import Image

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import asset_manifest  # noqa: E402

PROG = "generate_ground_textures.py"
OUT = "res://assets/ground/"
LIST = "ground_textures"
SIDE = 1024
# Of the files: 9 MB for all of them, where lossless ones take 30. The GPU's
# compression, on import, loses more.
QUALITY = 92

# How the engine lays them on the ground: repeats a metre, how much each patch
# is turned (0 to 1) so that no tile shows, and how strong the normals are.
LOOK = {
    "meadow": (0.28, 0.15, 0.8),
    "dry_grass": (0.28, 0.15, 0.8),
    "forest_floor": (0.26, 0.3, 0.9),
    "earth": (0.20, 0.3, 0.9),
    "cobble": (0.24, 0.1, 1.0),
    "rock": (0.10, 0.08, 1.0),
    "sand": (0.14, 0.08, 0.7),
    "snow": (0.10, 0.2, 0.6),
}


# -- Paint ---------------------------------------------------------------------

def noise(rng, wavelength, stretch=1.0):
    """Smooth noise that wraps round, about -1 to 1; [wavelength] in pixels,
    [stretch] times as long from left to right."""
    fz, fx = np.meshgrid(np.fft.fftfreq(SIDE), np.fft.rfftfreq(SIDE), indexing="ij")
    keep = np.exp(-0.5 * ((fx * stretch) ** 2 + fz ** 2) * (wavelength * 1.6) ** 2)
    found = np.fft.irfft2(np.fft.rfft2(rng.standard_normal((SIDE, SIDE))) * keep, (SIDE, SIDE))
    return np.clip((found - found.mean()) / (2.2 * found.std()), -1.0, 1.0)


def smoothstep(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def ramp(colours, t):
    """The colour at [t], 0 to 1, along a row of [colours]."""
    at = np.linspace(0.0, 1.0, len(colours))
    return np.stack([np.interp(t, at, [c[i] for c in colours]) for i in range(3)], axis=-1)


def cells(rng, across, jitter=0.85, stretch=1.0):
    """Stones: [across] of them from edge to edge, wrapping round. (The
    number of the stone at each pixel; how far it is from the next, in stones;
    the offset to its middle, in stones, as (x, z).)"""
    down = round(across * stretch)
    middle = np.stack(np.meshgrid(np.arange(across), np.arange(down)), axis=-1) + 0.5 + jitter * (rng.random((down, across, 2)) - 0.5)
    z, x = np.mgrid[0:SIDE, 0:SIDE]
    x, z = x * across / SIDE, z * down / SIDE
    column, row = np.floor(x).astype(int), np.floor(z).astype(int)
    first, second = np.full(x.shape, np.inf), np.full(x.shape, np.inf)
    number, away = np.zeros(x.shape, int), np.zeros((*x.shape, 2))
    for dz in range(-2, 3):
        for dx in range(-2, 3):
            c, r = column + dx, row + dz
            place = middle[r % down, c % across]
            ox, oz = x - (place[..., 0] + c - c % across), z - (place[..., 1] + r - r % down)
            distance = np.hypot(ox, oz)
            nearer = distance < first
            second = np.where(nearer, first, np.minimum(second, distance))
            first = np.where(nearer, distance, first)
            number = np.where(nearer, (r % down) * across + c % across, number)
            away[nearer] = np.stack([ox, oz], axis=-1)[nearer]
    return number, second - first, away


class Canvas:
    """A picture (0 to 255) with a height (0 to 1) that wraps round."""

    def __init__(self, colour, height):
        self.colour, self.height = np.array(np.broadcast_to(colour, (SIDE, SIDE, 3)), np.float64), np.array(np.broadcast_to(height, (SIDE, SIDE)), np.float64)

    def dab(self, x, z, length, width, angle, colour, lift, cover=0.9, bend=0.0, pointed=False, bristles=0.05, phase=0.0):
        """One dab of paint with its middle at (x, z): [colour], and [lift] is
        its height along its middle; it is bent by [bend] of its length."""
        reach = int(max(length, width) * (0.55 + abs(bend))) + 2
        dz, dx = np.mgrid[-reach:reach + 1, -reach:reach + 1].astype(float)
        along = (dx * np.cos(angle) + dz * np.sin(angle)) / (length / 2)
        across = (dz * np.cos(angle) - dx * np.sin(angle)) / (width / 2) - bend * 2.0 * length / width * (along * along - 0.4)
        wide = np.clip(1.0 - along, 0.0, 2.0) * 0.62 if pointed else 1.0
        inside = 1.0 - along ** 4 - (across / np.maximum(wide, 0.05)) ** 2
        # An edge about one pixel wide.
        paint = np.clip(inside * width * 0.35, 0.0, 1.0) * cover
        if bristles:
            paint = paint * (1.0 - 0.35 * np.clip(np.sin(across * 7.0 + phase) + np.abs(along) - 0.9, 0.0, 1.0))
        rows, columns = np.ix_((int(z) + dz[:, 0].astype(int)) % SIDE, (int(x) + dx[0].astype(int)) % SIDE)
        streaks = 1.0 + bristles * np.sin(across * 7.0 + phase) + 0.05 * along
        self.colour[rows, columns] += (np.asarray(colour) * streaks[..., None] - self.colour[rows, columns]) * paint[..., None]
        self.height[rows, columns] += (lift * (0.8 + 0.2 * np.clip(inside, 0.0, 1.0)) - self.height[rows, columns]) * paint

    def repaint(self, rng, count, length, width, angle, spread=0.3, jitter=8.0, cover=0.85, bristles=0.05):
        """Paints it over in [count] dabs that take the colour and the height of
        the picture under them. [angle] is one way for all, or an array."""
        source, heights = self.colour.copy(), self.height.copy()
        for x, z, a, size, tone, phase in zip(*rng.integers(SIDE, size=(2, count)), rng.normal(0, spread, count),
                                              rng.uniform(0.6, 1.25, count), rng.normal(0, 1, count), rng.uniform(0, 6.28, count)):
            way = angle if np.isscalar(angle) else angle[z, x]
            colour = source[z, x] + tone * jitter * np.array([1.0, 0.95, 0.8])
            self.dab(x, z, length * size, width * size, way + a, colour, heights[z, x], cover, bristles=bristles, phase=phase)

    def darken(self, amount, wide=6):
        """The dark of the hollows: what lies lower than its surroundings."""
        around = blur(self.height, wide)
        self.colour *= (1.0 + amount * np.clip((self.height - around) * 4.0, -1.0, 0.45))[..., None]


def blur(values, wide):
    fz, fx = np.meshgrid(np.fft.fftfreq(SIDE), np.fft.rfftfreq(SIDE), indexing="ij")
    return np.fft.irfft2(np.fft.rfft2(values) * np.exp(-2.0 * (np.pi * wide) ** 2 * (fx * fx + fz * fz)), (SIDE, SIDE))


# -- The textures: each gives (its canvas, how rough it is, how high its relief is) ----------

def _blades(rng, under, colours, tips, count, length, width, lean):
    """Grass: blades in tufts that lean their own way, the low ones dark."""
    canvas = Canvas(ramp(under, 0.5 + 0.5 * noise(rng, 40)), 0.1)
    tone, way = noise(rng, 90), noise(rng, 70)
    fresh = noise(rng, 150)
    for i in range(count):
        up = i / count  # Later ones lie on top: higher and lighter.
        x, z = rng.integers(SIDE, size=2)
        t = np.clip(0.15 + 0.55 * up + 0.22 * tone[z, x] + rng.normal(0, 0.10), 0.0, 1.0)
        colour = ramp(colours, t) + (np.array(tips) - ramp(colours, t)) * max(0.0, 0.35 * fresh[z, x] + 0.12 * rng.random())
        size = rng.uniform(0.7, 1.3)
        canvas.dab(x, z, length * size, width * rng.uniform(0.8, 1.3), -np.pi / 2 + lean * way[z, x] + rng.normal(0, 0.35),
                   colour, 0.15 + 0.6 * up + 0.2 * rng.random(), 0.95, bend=rng.normal(0, 0.10), pointed=True, bristles=0.04, phase=rng.random() * 6)
    canvas.darken(0.45, 7)
    return canvas


def meadow(rng):
    return _blades(rng, [(46, 76, 48), (62, 92, 54)], [(52, 78, 50), (84, 109, 66), (111, 133, 81), (143, 158, 100)],
                   (156, 164, 90), 9000, 78, 11, 0.9), 0.95, 9.0


def dry_grass(rng):
    return _blades(rng, [(112, 92, 52), (130, 112, 62)], [(122, 100, 56), (162, 138, 78), (190, 166, 98), (214, 194, 128)],
                   (142, 150, 82), 8500, 86, 9, 1.0), 0.95, 9.0


def forest_floor(rng):
    damp, moss = noise(rng, 60), smoothstep(noise(rng, 110) * 1.5 + 0.45)
    colour = ramp([(50, 44, 32), (72, 62, 44), (90, 78, 54)], 0.5 + 0.5 * damp)
    canvas = Canvas(colour, 0.3 + 0.12 * damp)
    canvas.repaint(rng, 2500, 60, 26, 0.0, 3.0, 7)
    leaves = [(112, 86, 54), (128, 98, 60), (98, 74, 50), (120, 106, 68), (88, 70, 48), (138, 116, 74)]
    for i in range(3600):  # Fallen leaves, fewer on the moss.
        x, z = rng.integers(SIDE, size=2)
        if rng.random() < 0.85 * moss[z, x]:
            continue
        up, shade = i / 3600, 0.62 + 0.38 * rng.random()
        colour = np.array(leaves[rng.integers(len(leaves))]) * shade
        size, angle, lift = rng.uniform(24, 44), rng.uniform(0, 6.28), 0.35 + 0.35 * up + 0.1 * rng.random()
        canvas.dab(x, z, size, size * 0.5, angle, colour, lift, 0.95, bend=rng.normal(0, 0.12), pointed=True, bristles=0.03)
        canvas.dab(x, z, size * 0.8, 2.4, angle, colour * 1.22, lift + 0.02, 0.6, bristles=0.0)
    for _ in range(9000):  # Moss, in short dabs.
        x, z = rng.integers(SIDE, size=2)
        if rng.random() < moss[z, x]:
            colour = ramp([(54, 70, 40), (76, 94, 52), (102, 118, 66)], rng.random())
            canvas.dab(x, z, rng.uniform(14, 26), rng.uniform(8, 13), rng.uniform(0, 6.28), colour, 0.45 + 0.35 * rng.random(), 0.9)
    for _ in range(34):  # Twigs.
        x, z = rng.integers(SIDE, size=2)
        canvas.dab(x, z, rng.uniform(70, 150), rng.uniform(5, 8), rng.uniform(0, 6.28), ramp([(70, 54, 40), (112, 92, 70)], rng.random()),
                   0.95, 0.95, bend=rng.normal(0, 0.06))
    canvas.darken(0.55, 8)
    return canvas, 0.95, 9.0


def _pebbles(rng, canvas, count, sizes, colours, lift):
    for _ in range(count):
        x, z = rng.integers(SIDE, size=2)
        size, angle, colour = rng.uniform(*sizes), rng.uniform(0, 6.28), ramp(colours, rng.random())
        canvas.dab(x + 2, z + 2, size * 1.2, size * 1.0, angle, colour * 0.5, 0.3, 0.55, bristles=0.0)
        canvas.dab(x, z, size, size * 0.78, angle, colour, lift, 1.0, bristles=0.03)
        canvas.dab(x, z, size * 0.5, size * 0.36, angle, colour * 1.14, lift + 0.06, 0.6, bristles=0.0)


def earth(rng):
    clods, wide = noise(rng, 34), noise(rng, 130)
    t = 0.5 + 0.28 * clods + 0.25 * wide
    canvas = Canvas(ramp([(82, 66, 52), (110, 91, 71), (134, 114, 90), (154, 135, 108)], t), 0.4 + 0.25 * clods + 0.1 * wide)
    canvas.repaint(rng, 1500, 110, 48, 0.0, 3.0, 8)
    canvas.repaint(rng, 4200, 52, 20, 0.0, 3.0, 8)
    _pebbles(rng, canvas, 110, (9, 26), [(98, 84, 70), (124, 110, 92), (152, 136, 114)], 0.75)
    canvas.darken(0.55, 9)
    return canvas, 0.95, 8.0


def cobble(rng):
    number, gap, away = cells(rng, 9, 0.7)
    gap = gap + 0.04 * noise(rng, 22)
    stone = smoothstep((gap - 0.07) / 0.16)
    tone, warm, tilt = rng.random(81), rng.random(81), rng.normal(0, 0.12, (81, 2))
    dome = stone * (0.62 + 0.22 * smoothstep(gap / 0.7) + 0.10 * tone[number]) + stone * (away * tilt[number]).sum(axis=-1)
    colours = ramp([(116, 110, 104), (146, 140, 130), (174, 166, 152)], tone[number])
    colours += (warm[number] - 0.5)[..., None] * np.array([18.0, 4.0, -14.0]) + 7.0 * noise(rng, 40)[..., None]
    colours *= (0.86 + 0.18 * smoothstep(gap / 0.6))[..., None]
    between = ramp([(60, 52, 42), (84, 74, 54), (82, 92, 56)], 0.5 + 0.5 * noise(rng, 60))
    canvas = Canvas(between + (colours - between) * stone[..., None], 0.12 + 0.8 * dome)
    # Round each stone, not over its edge.
    round_ = np.where(gap < 0.3, np.arctan2(away[..., 1], away[..., 0]) + np.pi / 2, 6.28 * tone[number])
    canvas.repaint(rng, 3400, 46, 24, round_, 0.6, 4, 0.55, 0.015)
    canvas.repaint(rng, 2600, 26, 11, round_, 0.8, 6, 0.5, 0.02)
    # The gaps again, where dabs ran over them.
    open_ = 0.85 * (1.0 - smoothstep((gap - 0.03) / 0.12))
    canvas.colour += (between - canvas.colour) * open_[..., None]
    canvas.height += (0.12 - canvas.height) * open_
    canvas.darken(0.6, 10)
    return canvas, 0.85, 13.0


def rock(rng):
    """Broken faces of stone: facets within facets, each with a slant of its own."""
    colour, height = np.zeros((SIDE, SIDE)), np.zeros((SIDE, SIDE))
    shift = (np.stack([noise(rng, 60), noise(rng, 60)], axis=-1) * 17).astype(int)
    z, x = np.mgrid[0:SIDE, 0:SIDE]
    bent = (z + shift[..., 1]) % SIDE, (x + shift[..., 0]) % SIDE
    cracks = np.ones((SIDE, SIDE))
    for across, stretch, share, crack in ((4, 1.5, 1.0, 0.05), (9, 1.6, 0.5, 0.06), (19, 1.4, 0.22, 0.0)):
        number, gap, away = (layer[bent] for layer in cells(rng, across, 1.0, stretch))
        many = across * round(across * stretch)
        slant, lift, tone = rng.normal(0, 0.45, (many, 2)), rng.uniform(-1, 1, many), rng.uniform(-1, 1, many)
        height += share * (0.6 * lift[number] + (away * slant[number]).sum(axis=-1))
        if across == 9:  # The strokes go the way of the face they are on.
            way = np.arctan2(slant[number][..., 1], slant[number][..., 0])
        colour += share * (0.75 * tone[number] - 0.6 * (away * slant[number]).sum(axis=-1))
        if crack:
            cracks *= 1.0 - (1.0 - smoothstep(gap / crack)) * 0.55 * smoothstep(0.55 + 0.9 * noise(rng, 110))
    height, cracks = blur((height - height.min()) / np.ptp(height), 0.8), np.clip(blur(cracks, 1.2), 0.0, 1.0)
    t = np.clip(0.5 + 0.34 * colour + 0.06 * noise(rng, 24), 0.0, 1.0)
    colours = ramp([(82, 80, 82), (108, 104, 100), (134, 128, 118), (162, 154, 140)], t)
    colours += noise(rng, 170)[..., None] * np.array([9.0, 3.0, -7.0])
    # A worn edge catches the eye, on the side where the next face falls away.
    edge = height - blur(height, 5)
    colours *= (1.0 + 1.6 * np.clip(edge, -0.10, 0.12))[..., None]
    canvas = Canvas(colours * (0.6 + 0.4 * cracks)[..., None], 0.1 + 0.8 * height - 0.12 * (1.0 - cracks))
    canvas.repaint(rng, 2400, 58, 22, way, 0.25, 4, 0.55, 0.03)
    canvas.repaint(rng, 4200, 30, 10, way, 0.35, 6, 0.5, 0.03)
    canvas.colour *= (0.3 + 0.7 * cracks)[..., None]
    canvas.height -= 0.15 * (1.0 - cracks)
    canvas.darken(0.5, 10)
    return canvas, 0.88, 14.0


def sand(rng):
    drift, bend = noise(rng, 150, 2.0), noise(rng, 170)
    z = np.mgrid[0:SIDE, 0:SIDE][0]
    ripple = 0.5 + 0.5 * np.sin(2 * np.pi * (14 * z / SIDE + 1.5 * bend) + 1.2 * noise(rng, 60))
    strength = 0.35 + 0.65 * smoothstep(0.5 + noise(rng, 190))
    height = 0.45 + 0.25 * drift + 0.28 * (ripple ** 1.5 - 0.4) * strength
    canvas = Canvas(ramp([(168, 140, 98), (190, 163, 118), (208, 183, 138), (222, 200, 158)], 0.45 + 0.9 * (height - 0.45) + 0.12 * noise(rng, 40)), height)
    canvas.repaint(rng, 2200, 130, 24, 0.0, 0.16, 4, 0.7)
    canvas.repaint(rng, 3600, 64, 12, 0.0, 0.2, 5, 0.6)
    canvas.darken(0.3, 14)
    return canvas, 0.93, 9.0


def snow(rng):
    drift, small = noise(rng, 130, 1.6), noise(rng, 46, 1.5)
    height = 0.5 + 0.28 * drift + 0.12 * small
    canvas = Canvas(ramp([(178, 196, 218), (206, 219, 234), (230, 237, 245), (246, 248, 250)], 0.62 + 1.1 * (height - 0.5)), height)
    canvas.repaint(rng, 1500, 150, 56, 0.2, 0.5, 3, 0.7, 0.008)
    canvas.repaint(rng, 1800, 74, 24, 0.2, 0.6, 4, 0.5, 0.012)
    canvas.darken(0.12, 20)
    return canvas, 0.65, 7.0


# -- Files -----------------------------------------------------------------------

def paint(name):
    """(the tile with the colour and the height, the one with the normal and the
    roughness), 8 bits RGBA."""
    canvas, rough, relief = globals()[name](np.random.default_rng(zlib.crc32(name.encode())))
    height = canvas.height
    low, high = np.percentile(height, (0.5, 99.5))
    height = np.clip((height - low) / (high - low), 0.0, 1.0)
    soft = blur(height, 1.2)
    slope_x, slope_z = (relief * (np.roll(soft, -1, axis) - np.roll(soft, 1, axis)) / 2 for axis in (1, 0))
    normal = np.stack([-slope_x, slope_z, np.ones_like(soft)], axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    # Smoother on the high parts, which are worn.
    roughness = np.clip(rough + 0.08 * (0.5 - soft), 0.0, 1.0)

    def tile(colours, alpha):
        return Image.fromarray(np.rint(np.clip(np.dstack([colours, alpha]), 0.0, 255.0)).astype(np.uint8), "RGBA")

    return tile(canvas.colour, height * 255), tile((normal * 0.5 + 0.5) * 255, roughness * 255)


# Compressed for the GPU, all in the same way, as Terrain3D wants them, and as
# they are: alpha is not see-through here, and a normal tile keeps its alpha.
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=false
compress/normal_map=2
mipmaps/generate=true
process/fix_alpha_border=false
detect_3d/compress_to=0
"""


def write(name):
    for res, image in zip(files(name), paint(name)):
        path = asset_manifest.abs_path(res)
        image.save(path, quality=QUALITY, alpha_quality=QUALITY, method=6, exact=True)
        if not os.path.exists(path + ".import"):
            with open(path + ".import", "w", encoding="utf-8") as f:
                f.write(IMPORT)
    return name


def write_list(path):
    lines = [f'[gd_resource type="Terrain3DAssets" load_steps={len(LOOK) * 3 + 1} format=3]', ""]
    for name in LOOK:
        for kind, file in zip(("albedo", "normal"), files(name)):
            lines.append(f'[ext_resource type="Texture2D" path="{file}" id="{name}_{kind}"]')
    for number, (name, (scale, turn, depth)) in enumerate(LOOK.items()):
        lines += ["", f'[sub_resource type="Terrain3DTextureAsset" id="{name}"]', f'name = "{name}"', f"id = {number}",
                  f'albedo_texture = ExtResource("{name}_albedo")', f'normal_texture = ExtResource("{name}_normal")',
                  f"normal_depth = {depth}", f"uv_scale = {scale}", f"detiling_rotation = {turn}"]
    listed = ", ".join(f'SubResource("{name}")' for name in LOOK)
    lines += ["", "[resource]", f'texture_list = Array[Terrain3DTextureAsset]([{listed}])', ""]
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


def files(name):
    return [f"{OUT}{LIST}.tres"] if name == LIST else [f"{OUT}{name}_albedo.webp", f"{OUT}{name}_normal.webp"]


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Paints the ground textures of the continent.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {name: files(name) for name in [*LOOK, LIST]}
    build = manifest.select(PROG, owned, args)
    os.makedirs(asset_manifest.abs_path(OUT), exist_ok=True)
    with multiprocessing.Pool(min(len(LOOK), os.cpu_count())) as pool:
        for name in pool.imap(write, [name for name in build if name != LIST]):
            print(f"{PROG}: painted {name}")
    if LIST in build:
        write_list(asset_manifest.abs_path(owned[LIST][0]))
        print(f"{PROG}: wrote {owned[LIST][0]}")
    manifest.record([file for name in build for file in owned[name]], asset_manifest.tool_path(__file__))


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Pictures of what decides which ground lies where, beside what is painted (#306;
docs/design/world-building.md, "The land decides").

    tools/worldgen/preview_causes.py                          # the continent, 8 m a pixel
    tools/worldgen/preview_causes.py --at 1200,-300           # a kilometre round a place, 2 m a pixel
    tools/worldgen/preview_causes.py --at 1200,-300 --metres 500 --out DIR

It works them out from the detailed ground in world_build/ (or --world), as build_regions.py does, so
that needs not have run. It writes a picture for each cause of data/world/ground_causes.json, white where there is all
of it; one for each number that the shader is told (damp, loose, stones), grey where it is 0; and paint.jpg, a colour
for each ground. With --at they are one sheet, at_<x>_<z>.jpg.

It needs the environment of build_ground.py. Exit codes: 0 done, 2 bad usage or no built ground there.
"""

import argparse
import multiprocessing
import os
import sys

import ground_env

PROG = "preview_causes.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402

import build_regions  # noqa: E402
import causes  # noqa: E402
import grids  # noqa: E402
import ground_views  # noqa: E402
import paint  # noqa: E402
import render  # noqa: E402
import tiles as tile_files  # noqa: E402

EVERY = 4  # vertices from pixel to pixel in the pictures of the continent
COLOURS = {"grassland": (118, 158, 72), "plains": (204, 188, 104), "heath": (140, 98, 92), "leaf_wood": (164, 96, 44),
           "fir_wood": (92, 70, 40), "beach": (236, 220, 164), "desert": (232, 168, 92), "desert_pan": (196, 120, 76),
           "earth": (110, 84, 60), "river_stones": (70, 110, 160), "scree": (168, 168, 160), "rock": (110, 112, 120),
           "snow": (250, 250, 255), "marsh": (60, 116, 100),
           "boulders": (40, 70, 110), "river_sand": (190, 200, 150), "mud_bed": (92, 74, 84), "leaf_mud": (70, 44, 36), "wadi": (250, 214, 170),
           "gravel_bar": (130, 160, 190), "sand_bar": (222, 214, 150), "mud": (120, 100, 100), "shingle": (170, 180, 200), "sea_rock": (90, 90, 130)}
UNKNOWN = (255, 0, 255)

_painter = None  # What the workers get from this process.


def layers_at(painter, grid):
    """Name -> its picture (RGB, 0 to 255) of [grid]: the causes, what the shader is told, and the paint."""
    height = build_regions.ground_at(grid.grown(painter.margin))
    there = painter.causes.at(grid, height)
    control, colour = painter.paint(grid, height)
    more = round(painter.margin / grid.pixel)
    light = ground_views._light(height[more:-more, more:-more], grid.pixel)
    found = {name: 255.0 * there[name] for name in causes.NAMES}
    found["damp"] = colour[..., 3].astype(np.float64)
    for name, shift in (("loose", 9), ("stones", 4)):
        much = (control >> np.uint32(shift) & np.uint32(31)).astype(np.int32)
        found[name] = 127.5 + 8.5 * np.where(much > 15, much - 32, much)
    found = {name: np.repeat(values[..., None], 3, axis=2) for name, values in found.items()}
    palette = np.array([COLOURS.get(name, UNKNOWN) for name in paint.GROUNDS] + [UNKNOWN] * (32 - len(paint.GROUNDS)), np.float64)
    much = (control >> np.uint32(14) & np.uint32(255))[..., None] / 255.0
    found["paint"] = (palette[control >> np.uint32(27)] * (1.0 - much) + palette[control >> np.uint32(22) & np.uint32(31)] * much) * light
    return {name: np.clip(values, 0, 255).astype(np.uint8) for name, values in found.items()}


def _part(place):
    grid = paint.region_grid(*place, build_regions.SIZE, build_regions._tiles.pixel)
    return place, {name: values[::EVERY, ::EVERY] for name, values in layers_at(_painter, grid).items()}


def write_whole(out, jobs):
    size = build_regions.SIZE // EVERY
    half = round(build_regions._tiles.size / (build_regions.SIZE * build_regions._tiles.pixel)) // 2
    places = [(x, z) for z in range(-half, half) for x in range(-half, half)]
    whole = {}
    # They inherit the painter and the tiles.
    with multiprocessing.get_context("fork").Pool(jobs) as pool:
        for (x, z), layers in pool.imap_unordered(_part, places, chunksize=4):
            for name, values in layers.items():
                picture = whole.setdefault(name, np.zeros((2 * half * size, 2 * half * size, 3), np.uint8))
                picture[(z + half) * size:(z + half + 1) * size, (x + half) * size:(x + half + 1) * size] = values
    for name, picture in whole.items():
        Image.fromarray(picture, "RGB").save(os.path.join(out, name + ".jpg"), quality=90)
    return sorted(whole)


def write_place(out, x, z, metres):
    pixel = build_regions._tiles.pixel
    count = max(round(metres / pixel), 16)
    grid = grids.Grid(round((x - metres / 2) / pixel) * pixel, round((z - metres / 2) / pixel) * pixel, pixel, count)
    layers = layers_at(_painter, grid)
    across, line = 4, 26
    sheet = Image.new("RGB", (across * count, -(-len(layers) // across) * (count + line)), render.PAPER)
    draw = ImageDraw.Draw(sheet)
    for i, (name, values) in enumerate(layers.items()):
        at = (i % across * count, i // across * (count + line))
        draw.text((at[0] + 6, at[1] + 2), name.replace("_", " "), font=render._font(18), fill=render.INK)
        sheet.paste(Image.fromarray(values, "RGB"), (at[0], at[1] + line))
    path = os.path.join(out, f"at_{x:g}_{z:g}.jpg")
    sheet.save(path, quality=92)
    return path


def main():
    global _painter
    parser = argparse.ArgumentParser(prog=PROG, description="Pictures of what decides which ground lies where, beside what is painted.")
    parser.add_argument("--world", default=os.path.join(build_regions.REPO, "world_build"), help="where the ground is built")
    parser.add_argument("--out", help="the folder for the pictures (default: causes/ in the world)")
    parser.add_argument("--at", metavar="X,Z", help="one sheet of the land round this place, instead of the continent")
    parser.add_argument("--metres", type=float, default=1000.0, help="with --at: how far that is across (default 1000)")
    parser.add_argument("--jobs", type=int, default=min(12, os.cpu_count()), help="how many regions at once (default 12)")
    args = parser.parse_args()
    try:
        place = [float(v) for v in args.at.split(",")] if args.at else None
        if place is not None and len(place) != 2 or args.jobs < 1 or args.metres <= 0:
            raise ValueError
    except ValueError:
        parser.error("give a place as --at X,Z, and --metres and --jobs above 0")
    out = args.out or os.path.join(args.world, "causes")
    try:
        build_regions._tiles = tile_files.Tiles.built(os.path.join(args.world, "ground"))[0]
        _painter = paint.Painter(args.world, with_parts=True)
        os.makedirs(out, exist_ok=True)
        if place is not None:
            print(f"{PROG}: {write_place(out, *place, args.metres)}")
        else:
            print(f"{PROG}: {', '.join(write_whole(out, args.jobs))} in {out}")
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole ground in {args.world} (run build_ground.py first): {error}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())

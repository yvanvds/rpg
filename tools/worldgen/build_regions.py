#!/usr/bin/env python3
"""Turns the detailed ground into the files Terrain3D reads, painted (#267;
docs/design/world-building.md, "The ground's regions").

    tools/worldgen/build_ground.py       # first: the detailed ground
    tools/worldgen/build_regions.py      # then this: world_build/terrain/
    godot --headless -s tools/worldgen/check_regions.gd
    tools/worldgen/build_regions.py --only x3z3   # only those of a tile of the ground (repeatable): "A few tiles at a time" there
    tools/worldgen/build_regions.py --world DIR --jobs 4

It reads world_build/ (or --world), and makes a region of 256 x 256 vertices, 2 m
apart, of each 512 x 512 m that is not all deep sea: its heights, which grounds
lie on it (paint.py) by what the land is like there (causes.py), and its shade.
Godot, without a display or a GPU, then writes them (import_regions.gd) in
world_build/terrain/:

- terrain3d_<x>_<z>.res: the regions; what Terrain3D's data_directory takes;
- terrain.json: the spacing, the size of a region, how many there are, the names
  of the grounds, and which ground it was made from. It is written last, so
  without it the folder is not whole.

The same input gives the same regions. It needs the environment of
build_ground.py, and Godot with the project imported.

Exit codes: 0 done, 1 Godot could not write the regions, 2 bad usage, no built
ground there, or the environment or Godot is missing.
"""

import argparse
import json
import multiprocessing
import os
import shutil
import subprocess
import sys
import tempfile
import time

import ground_env

PROG = "build_regions.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402

import farmland  # noqa: E402
import paint  # noqa: E402
import some_tiles  # noqa: E402
import stands  # noqa: E402
import tiles as tile_files  # noqa: E402
import towns  # noqa: E402

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SIZE = 256  # vertices along a region
MOST = 32  # regions along the world, the most Terrain3D takes
# Metres from the level of the sea: a region that lies wholly below this is left
# out. Less deep, the end of the sea bed can be seen through the water.
DEEP = -40.0

_painter, _tiles, _raw = None, None, None  # What the workers get from this process.


def ground_at(grid):
    """The ground at [grid]; past the edge of the world it goes on level."""
    height = _tiles.read(grid)
    x, z = grid.axes()
    half = _tiles.size / 2
    inside = [np.clip(np.arange(grid.count), *np.flatnonzero(np.abs(at) <= half)[[0, -1]]) for at in (z, x)]
    return height[np.ix_(*inside)]


def make_region(place):
    """Writes <x>_<z>.raw for import_regions.gd: the heights, the control map and
    the colour map, one after another. Returns whether there is a region."""
    grid = paint.region_grid(*place, SIZE, _tiles.pixel)
    height = ground_at(grid.grown(_painter.margin))
    more = round(_painter.margin / _tiles.pixel)
    inside = height[more:-more, more:-more]
    if inside.max() < _painter.sea_level + DEEP:
        return False
    control, colour = _painter.paint(grid, height)
    with open(os.path.join(_raw, f"{place[0]}_{place[1]}.raw"), "wb") as f:
        f.write(inside.astype("<f4").tobytes() + control.astype("<u4").tobytes() + colour.tobytes())
    return True


def file_of(place):
    """The file of a region, as Terrain3D calls it."""
    return "terrain3d" + "".join(f"{'-' if v < 0 else '_'}{abs(v):02d}" for v in place) + ".res"


def build(world, jobs, godot, only=None):
    global _painter, _tiles, _raw
    start = time.perf_counter()

    def say(text):
        print(f"{time.perf_counter() - start:6.0f} s  {text}", flush=True)

    some, _ = some_tiles.of(only, world, "terrain/terrain.json", "regions", PROG)
    _tiles, ground = tile_files.Tiles.built(os.path.join(world, "ground"))
    missing = [name for name in _tiles.names() if not os.path.exists(_tiles.height_path(name))]
    if missing:
        raise FileNotFoundError(f"{len(missing)} tiles of the ground are not built: {', '.join(missing[:8])}")
    old = [name for name in _tiles.names() if ground["tiles"].get(name) != ground["input"]]
    if old:
        print(f"{PROG}: careful: {len(old)} tiles are of an earlier layout or tool, and don't fit the others", flush=True)
    _painter = paint.Painter(world, with_parts=True)
    # The fields round the towns: what is ploughed, and dug.
    fields = farmland.Built(world, ground["input"])
    _painter.with_fields(fields)
    # And the streets and the land of the towns (#497), and what is dug for their houses (#493).
    houses = towns.Built(world, ground["input"])
    _painter.with_towns(houses)
    _tiles = towns.Dug(farmland.Dug(_tiles, fields), houses)
    across = _tiles.size / (SIZE * _tiles.pixel)
    if across % 2 or across > MOST:
        raise ValueError(f"a world of {_tiles.size:g} m is not an even number of regions of {SIZE * _tiles.pixel:g} m, at most {MOST}")

    out = os.path.join(world, "terrain")
    half = int(across) // 2
    places = [(x, z) for z in range(-half, half) for x in range(-half, half)]
    if some is not None:
        places = [(column - half, row - half) for column, row in some.corners(SIZE * _tiles.pixel)]
    else:
        shutil.rmtree(out, ignore_errors=True)
        os.makedirs(out)
    # Beside those that are there, so that nothing is lost when it goes wrong.
    with tempfile.TemporaryDirectory(dir=out, prefix="raw_") as _raw:
        # They inherit the painter and the tiles.
        with multiprocessing.get_context("fork").Pool(jobs) as pool:
            kept = sum(pool.imap_unordered(make_region, places, chunksize=4))
        say(f"{kept} of {len(places)} regions are painted; the others are deep sea")

        facts = {"spacing": _tiles.pixel, "region_size": SIZE, "regions": kept, "grounds": paint.GROUNDS,
                 "sea_level": _painter.sea_level, "deep": DEEP, "ground": ground["input"]}
        with open(os.path.join(_raw, "terrain.json"), "w", encoding="utf-8") as f:
            json.dump(facts, f, indent=1)
            f.write("\n")
        made = os.path.join(_raw, "made")
        os.makedirs(made)
        done = subprocess.run([godot, "--headless", "--path", REPO, "-s", "res://tools/worldgen/import_regions.gd", "--", _raw, made],
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
        written = [name for name in os.listdir(made) if name.endswith(".res")]
        # Godot exits 0 after many an error, too.
        if done.returncode or "IMPORTED" not in done.stdout or len(written) != kept:
            print(f"{done.stdout}\n{PROG}: Godot wrote {len(written)} of {kept} regions, and exited with {done.returncode}", file=sys.stderr)
            return 1
        for name in {file_of(place) for place in places} - set(written):
            if os.path.exists(os.path.join(out, name)):
                os.remove(os.path.join(out, name))
        for name in written:
            os.replace(os.path.join(made, name), os.path.join(out, name))
        if some is not None:
            facts["regions"] = sum(name.endswith(".res") for name in os.listdir(out))
        with open(os.path.join(_raw, "terrain.json"), "w", encoding="utf-8") as f:
            json.dump(facts, f, indent=1)
            f.write("\n")
        os.replace(os.path.join(_raw, "terrain.json"), os.path.join(out, "terrain.json"))
    size = sum(os.path.getsize(os.path.join(out, name)) for name in written) / 1e6
    say(f"written to {out}: {kept} regions{f', those of {some}' if some else ''}, {size:.0f} MB")
    return 0


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Turns the detailed ground into Terrain3D's painted regions.")
    parser.add_argument("--world", default=os.path.join(REPO, "world_build"), help="where the ground is built; the regions go in its terrain/")
    some_tiles.add_to(parser)
    parser.add_argument("--jobs", type=int, default=min(12, os.cpu_count()), help="how many regions to paint at once (default 12)")
    parser.add_argument("--godot", default="godot", help="the Godot to run (default: the one on PATH)")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    if shutil.which(args.godot) is None:
        print(f"{PROG}: `{args.godot}` is not on PATH", file=sys.stderr)
        return 2
    try:
        return build(os.path.abspath(args.world), args.jobs, args.godot, args.only)
    except stands.SettingsError as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 2
    except (OSError, KeyError, ValueError) as error:
        what = f"map.json has no {error}: build the ground again" if isinstance(error, KeyError) else error
        print(f"{PROG}: no whole ground in {args.world} (run build_ground.py first): {what}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

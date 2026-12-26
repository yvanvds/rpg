#!/usr/bin/env python3
"""Builds the detailed ground of the whole world, a height every 2 m, from its
layout spec (#265; docs/design/world-building.md, "The detailed ground").

    tools/worldgen/build_ground.py                      # the whole continent
    tools/worldgen/build_ground.py --only x3z3          # one tile (repeatable)
    tools/worldgen/build_ground.py --jobs 2             # at most two tiles at once
    tools/worldgen/build_ground.py --spec FILE --out DIR --tile 1024

It needs the virtual environment whose setup is in that chapter, and goes on in
it by itself. It builds the coarse map too (build_world.py), in world_build/.
Then it erodes the whole continent at 8 m a pixel, and each tile of 2 x 2 km on
its own at 2 m (erode.py); joins the tiles; and cuts the coast, the lakes and
the rivers in them (waters.py). What was eroded from the same input is used
again, so a build that was stopped goes on where it was. It writes, in
world_build/ground/:

- height_x<column>z<row>.npy: the tiles, 1025 x 1025 heights in metres, both
  edges included; x0z0 is the north-west one;
- water.json: the rivers as lines, with the level, the width and the depth at each point,
  and the lakes;
- ground.json: the size, the pixel, and which input each tile was built from;
- relief.jpg and slope.jpg, and tile_<name>.jpg with both for one tile;
- eroded/ and continent.npy, for the next run.

The same input gives the same bytes, whatever --jobs. Then run check_ground.py.

It does not know rivers for ships and rivers with arms yet (#304): it stops at a layout
that has them, before it writes anything.

Exit codes: 0 done, 1 the layout is wrong or has such a river (one line for each), 2 bad
usage, or the environment is missing.
"""

import argparse
import gc
import glob
import hashlib
import importlib.metadata
import json
import multiprocessing
import os
import sys
import time
from concurrent.futures import ProcessPoolExecutor, as_completed

import ground_env

PROG = "build_ground.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402

import build_world  # noqa: E402
import erode  # noqa: E402
import ground_views  # noqa: E402
import layout as layouts  # noqa: E402
import render  # noqa: E402
import terrain  # noqa: E402
import tiles as tile_files  # noqa: E402

START = time.perf_counter()
HERE = os.path.dirname(os.path.abspath(__file__))
# What the eroded ground depends on, beside the layout.
SOURCES = ["layout.py", "noise.py", "terrain.py", "rivers.py", "courses.py", "grids.py", "runoff.py", "waters.py", "erode.py", "tiles.py"]
PACKAGES = ["numpy", "scipy", "numba", "landlab"]
# Gigabytes of memory, as measured: what this process keeps, and what each
# process that erodes a tile of 2 km takes.
BASE_GB, TILE_GB = 1.1, 2.7

# What each worker process gets from this one.
_erosion, _tiles = None, None


def input_of(layout, side):
    """A short name for everything the eroded ground depends on."""
    parts = [json.dumps(layout, sort_keys=True), f"tile {side:g}"]
    parts += [f"{package} {importlib.metadata.version(package)}" for package in PACKAGES]
    for source in SOURCES:
        with open(os.path.join(HERE, source), encoding="utf-8") as f:
            parts.append(f.read())
    return hashlib.sha256("\n".join(parts).encode()).hexdigest()[:16]


def peak_gb():
    """The most memory this process has used. Not getrusage(), which gives a
    new process the peak of the one that started it."""
    with open("/proc/self/status", encoding="ascii") as f:
        return next(int(line.split()[1]) for line in f if line.startswith("VmHWM:")) / 1e6


def erode_tile(name):
    tile_files.save(_tiles.eroded_path(name), _erosion.tile(_tiles.grid(name, tile_files.BLEND)))
    gc.collect()  # Landlab's grids are garbage that refers to itself.
    return name, peak_gb()


def finish_tile(name, there):
    """The eroded ground of a tile, joined to those of its neighbours that are
    in [there], and what is built into it. A step that changes the ground
    afterwards, such as roads and level plots for towns, goes here, before the
    water."""
    grid = _tiles.grid(name)
    height = _tiles.join(name, there)
    height = _erosion.waters.shape(grid, height)
    tile_files.save(_tiles.height_path(name), height)
    ground_views.write_tile(os.path.join(_tiles.folder, f"tile_{name}.jpg"), height, grid, _erosion.waters)
    return name, peak_gb()


def start_worker(*shared):
    global _erosion, _tiles
    _erosion, _tiles = shared


def run_all(pool, job, names, done, *more):
    """[job] for each of [names], and with what [more] it takes; calls [done]
    with each name as it is ready. Returns the most memory a process used, in GB."""
    peak = 0.0
    for future in as_completed([pool.submit(job, name, *more) for name in names]):
        name, used = future.result()
        peak = max(peak, used)
        done(name)
    return peak


def write_json(path, facts):
    with open(path + ".part", "w", encoding="utf-8") as f:
        json.dump(facts, f, indent=1, sort_keys=True)
        f.write("\n")
    os.replace(path + ".part", path)


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def write_coarse_map(world, layout, out):
    """The coarse map, so that it is always of the same layout as the ground."""
    before = read_json(os.path.join(out, "map.json"))
    build_world.write(world, layout, out)
    if read_json(os.path.join(out, "map.json")) != before or not os.path.exists(os.path.join(out, "overview.png")):
        render.write_previews(world, out)


def build(args, layout, world, parser):
    folder = os.path.join(args.out, "ground")
    tiles = tile_files.Tiles(folder, layout["size"], args.tile, erode.PIXEL)
    names = tiles.names()
    for name in args.only or []:
        if name not in names:
            parser.error(f"--only {name}: there is no such tile; they are {names[0]} to {names[-1]}")
    asked = [name for name in names if not args.only or name in args.only]
    jobs = args.jobs or max(1, min(os.cpu_count() // 2, int((args.memory - BASE_GB) / (TILE_GB * (args.tile / tile_files.SIDE) ** 2))))

    def say(text):
        print(f"{time.perf_counter() - START:6.0f} s  {text}", flush=True)

    os.makedirs(os.path.join(folder, "eroded"), exist_ok=True)
    write_coarse_map(world, layout, args.out)
    say("the coarse map is built")
    source = input_of(layout, args.tile)
    facts_path = os.path.join(folder, "ground.json")
    same = {"size": layout["size"], "tile": args.tile, "pixel": erode.PIXEL}
    facts = read_json(facts_path)
    if any(facts.get(key) != value for key, value in same.items()):
        # Tiles of another size have the same names: none of them can stay.
        facts = {}
        for path in glob.glob(tiles.height_path("*")) + glob.glob(tiles.eroded_path("*")) + glob.glob(os.path.join(folder, "tile_*.jpg")):
            os.remove(path)
    facts = {"continent": "", "eroded": {}, "tiles": {}} | facts | same | {"input": source, "sea_level": world.sea_level}
    if args.force:
        facts["continent"], facts["eroded"] = "", {n: s for n, s in facts["eroded"].items() if n not in asked}
    continent_path = os.path.join(folder, "continent.npy")

    erosion = erode.Erosion(world)
    if facts["continent"] == source and os.path.exists(continent_path):
        continent = np.load(continent_path)
    else:
        continent = erosion.continent()
        gc.collect()
        tile_files.save(continent_path, continent)
        facts["continent"] = source
        write_json(facts_path, facts)
        say(f"the continent is eroded at {erode.CONTINENT:g} m a pixel")
    erosion.use_continent(continent)

    def fresh(name):
        return facts["eroded"].get(name) == source and os.path.exists(tiles.eroded_path(name))

    todo, count = [name for name in asked if not fresh(name)], 0

    def eroded(name):
        nonlocal count
        count += 1
        facts["eroded"][name] = source
        write_json(facts_path, facts)
        say(f"tile {name} is eroded ({count} of {len(todo)})")

    # New processes, not forked ones: those hang in the threads Landlab uses.
    # In them it uses one each.
    os.environ["OMP_NUM_THREADS"] = "1"
    with ProcessPoolExecutor(jobs, multiprocessing.get_context("spawn"), start_worker, (erosion, tiles)) as pool:
        peak = run_all(pool, erode_tile, todo, eroded)
        there = {name for name in names if fresh(name)}
        # An edge belongs to the tiles on both sides of it.
        touched = {other for name in asked for other in tiles.round_about(name)} & there
        finished = run_all(pool, finish_tile, [name for name in names if name in touched],
                           lambda name: facts["tiles"].update({name: source}), there)
    write_json(os.path.join(folder, "water.json"), erosion.waters.describe())
    write_json(facts_path, facts)
    ground_views.write_whole(tiles, erosion.waters)
    say(f"done, with {jobs} at once; at most {peak_gb():.1f} GB of memory for the continent, and {max(peak, finished):.1f} GB for each tile")
    old = [name for name in names if facts["tiles"].get(name, source) != source]
    if old:
        print(f"{len(old)} other tiles are of an earlier layout or tool, and don't fit these: build them again too")
    print(f"Written to {folder}: {', '.join(asked) if args.only else f'{len(names)} tiles'}")


def not_yet(layout):
    """What this cannot build yet: the rivers for ships and the arms of a delta (#303)."""
    return [f"{layouts.label(feature)}: the detailed ground cannot have {what} yet (#304)"
            for feature in layouts.of_type(layout, "river")
            for field, what in (("ships_from", "a river for ships"), ("arm_of", "an arm of a river")) if field in feature]


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Builds the detailed ground of the world from its layout spec.")
    parser.add_argument("--spec", default=os.path.join(build_world.REPO, "data", "world", "layout.json"), help="the layout")
    parser.add_argument("--out", default=os.path.join(build_world.REPO, "world_build"), help="where the output goes")
    parser.add_argument("--only", action="append", metavar="TILE", help="build only this tile, such as x3z3 (repeatable); relief.jpg has their names")
    parser.add_argument("--force", action="store_true", help="erode again what was eroded from the same input")
    parser.add_argument("--jobs", type=int, help="how many tiles at once (default: what --memory allows, at most half the cores)")
    parser.add_argument("--memory", type=float, default=16.0, metavar="GB", help="how much memory to use, about (default 16)")
    parser.add_argument("--tile", type=float, default=tile_files.SIDE, metavar="METRES", help="the side of a tile (default 2048)")
    args = parser.parse_args()
    if args.jobs is not None and args.jobs < 1:
        parser.error("--jobs must be at least 1")
    try:
        layout = layouts.load(args.spec)
        if not_yet(layout):
            raise layouts.LayoutError(not_yet(layout))
        world = terrain.World(layout, erode.COARSE)
    except layouts.LayoutError as error:
        for problem in error.problems:
            print(f"{PROG}: {args.spec}: {problem}", file=sys.stderr)
        return 1
    if args.tile < 256 or args.tile % erode.COARSE or layout["size"] % args.tile:
        parser.error(f"--tile must be at least 256 and a multiple of {erode.COARSE:g}, and divide the world's {layout['size']:g} m")
    build(args, layout, world, parser)
    return 0


if __name__ == "__main__":
    sys.exit(main())

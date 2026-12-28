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
its own at 2 m (erode.py); joins the tiles; cuts the coast, the lakes and
the rivers in them (waters.py); and lets the rain run over the whole of it, for the
brooks, which it cuts too (streams.py); and last of all it lays the roads (roads.py), the ways up into the
mountains (climbs.py) that climbs.json beside the layout has, and the small lakes (small_lakes.py) of small_lakes.json there. What was eroded from the same input is used
again, so a build that was stopped goes on where it was. It writes, in
world_build/ground/:

- height_x<column>z<row>.npy: the tiles, 1025 x 1025 heights in metres, both
  edges included; x0z0 is the north-west one;
- water.json: the rivers as lines, with the level, the width and the depth at each point,
  and the lakes; and what is known of each brook and each small lake. streams.npy has the points of the brooks, and small_lakes.npy
  where the small lakes are;
- roads.json: each road between two forks, what it is and where it crosses water; roads.npy has their points;
- drained_<tile>.npy and wetness_<tile>.npy: how much water runs through each place, and how wet
  it is, as large as the heights;
- ground.json: the size, the pixel, and which input each tile was built from;
- relief.jpg and slope.jpg, and tile_<name>.jpg with both for one tile;
- eroded/ and continent.npy, for the next run.

The same input gives the same bytes, whatever --jobs. Then run check_ground.py.

Exit codes: 0 done, 1 the layout is wrong (one line for each problem), 2 bad usage, or the
environment is missing.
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
import tempfile
import time
from concurrent.futures import ProcessPoolExecutor, as_completed

import ground_env

PROG = "build_ground.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402

import build_world  # noqa: E402
import climbs  # noqa: E402
import erode  # noqa: E402
import grids  # noqa: E402
import ground_views  # noqa: E402
import layout as layouts  # noqa: E402
import render  # noqa: E402
import roads  # noqa: E402
import small_lakes  # noqa: E402
import streams  # noqa: E402
import terrain  # noqa: E402
import tiles as tile_files  # noqa: E402

START = time.perf_counter()
HERE = os.path.dirname(os.path.abspath(__file__))
# What the eroded ground depends on, beside the layout.
SOURCES = ["layout.py", "noise.py", "terrain.py", "rivers.py", "courses.py", "grids.py", "runoff.py", "waters.py", "erode.py", "tiles.py"]
# And what the brooks and the roads do, which are laid on that: a change to those erodes nothing again.
LATER_SOURCES = [os.path.join(HERE, "streams.py"), streams.SETTINGS, os.path.join(HERE, "roads.py"), os.path.join(HERE, "road_plan.py"), roads.SETTINGS, roads.CAVES,
                 os.path.join(HERE, "climbs.py"), os.path.join(HERE, "flats.py"), os.path.join(HERE, "small_lakes.py")]
PACKAGES = ["numpy", "scipy", "numba", "landlab"]
# Gigabytes of memory, as measured: what this process keeps, and what each
# process that erodes a tile of 2 km takes.
BASE_GB, TILE_GB = 1.1, 2.7

SHAPED = ["height", "level", "wet", "way"]  # what shape_tile() writes

# What each worker process gets from this one.
_erosion, _tiles = None, None


def input_of(layout, side):
    """A short name for everything the eroded ground depends on. Not the settlements and the roads: they lie on it (#381, #382)."""
    parts = [json.dumps({key: value for key, value in layout.items() if key not in ("settlements", "roads")}, sort_keys=True), f"tile {side:g}"]
    parts += [f"{package} {importlib.metadata.version(package)}" for package in PACKAGES]
    for source in SOURCES:
        with open(os.path.join(HERE, source), encoding="utf-8") as f:
            parts.append(f.read())
    return _short("\n".join(parts))


def finished_input(source, layout, ways, lakes):
    """The same for the finished ground, with its brooks, its roads, its [ways] up into the mountains and its small [lakes]."""
    parts = [source, json.dumps([layout.get("settlements"), layout.get("roads"), climbs.shaping(ways), small_lakes.shaping(lakes)], sort_keys=True)]
    for path in LATER_SOURCES:
        with open(path, encoding="utf-8") as f:
            parts.append(f.read())
    return _short("\n".join(parts))


def _short(text):
    return hashlib.sha256(text.encode()).hexdigest()[:16]


def peak_gb():
    """The most memory this process has used. Not getrusage(), which gives a
    new process the peak of the one that started it."""
    with open("/proc/self/status", encoding="ascii") as f:
        return next(int(line.split()[1]) for line in f if line.startswith("VmHWM:")) / 1e6


def erode_tile(name):
    tile_files.save(_tiles.eroded_path(name), _erosion.tile(_tiles.grid(name, tile_files.BLEND)))
    gc.collect()  # Landlab's grids are garbage that refers to itself.
    return name, peak_gb()


def shape_tile(name, there, folder):
    """Writes the eroded ground of a tile, joined to those of its neighbours that are
    in [there], with what is built into it, for the brooks to run over; and what they have to know of
    the water in it. A tile that is not there is as coarse as the continent. Level plots for towns
    can go here, before the water. The roads come after the brooks (lay_roads())."""
    grid = _tiles.grid(name)
    height = _tiles.join(name, there) if name in there else _erosion._continent.at(grid)
    height = _erosion.waters.shape(grid, height)
    for kind, values in zip(SHAPED, (height, *streams.water_near(_erosion.waters, grid, height))):
        np.save(os.path.join(folder, f"{kind}_{name}.npy"), values)
    return name, peak_gb()


def draw_tile(name, lines, ponds):
    height = np.load(_tiles.height_path(name))
    ground_views.write_tile(os.path.join(_tiles.folder, f"tile_{name}.jpg"), height, _tiles.grid(name), _erosion.waters, lines, ponds)
    return name, peak_gb()


def part_of(tiles, name):
    """Where a tile lies in the ground of the whole world, with both its edges."""
    column, row = tiles.place(name)
    step = round(tiles.side / tiles.pixel)
    return np.s_[row * step:(row + 1) * step + 1, column * step:(column + 1) * step + 1]


def lay_streams(world, erosion, tiles, folder):
    """The brooks of the whole world, on the ground that shape_tile() wrote into [folder]."""
    grid = grids.Grid(-tiles.size / 2, -tiles.size / 2, tiles.pixel, round(tiles.size / tiles.pixel) + 1)
    whole = [np.empty(grid.shape, dtype) for dtype in (np.float32, np.float32, bool, np.float32)]
    for name in tiles.names():
        for kind, into in zip(SHAPED, whole):
            into[part_of(tiles, name)] = np.load(os.path.join(folder, f"{kind}_{name}.npy"))
    return streams.Streams(world, erosion.waters, streams.read_settings(), grid, *whole)


def lay_roads(world, erosion, laid, wetness, ways, lakes):
    """The roads, on the ground of the Streams [laid], which it changes: (their points, what is known of them, the SmallLakes, and the climbs.Uncut ground if there are ways up or small
    lakes). They come last, for they have to know where every brook is: they cross each of those square, and it does not run along them (#382). After them the [ways] up into the
    mountains (climbs.py), which join them, and the small [lakes] (small_lakes.py), which keep off them all. Those change [wetness] and the brooks too."""
    brooks = [stream.line for stream in laid.streams]
    network = roads.Roads(world, erosion.waters, brooks, roads.read_settings(), laid.grid, laid.ground)
    known = erosion.waters.describe()
    uncut = climbs.Uncut(laid.ground, laid.drained, wetness, network, (laid.points(), water_facts(known, laid))) if ways or lakes else None
    climbs.Climbs(world, erosion.waters, brooks, network, ways, laid.grid, laid.ground, laid.drained)
    lines = [np.array(river["points"]) for river in known["rivers"]], [road.line[:, [roads.X, roads.Z, roads.WIDTH]] for road in network.roads]
    pressed = small_lakes.SmallLakes(world.seed, lines[0], laid.streams, lines[1], lakes, laid.grid, laid.ground, laid.drained, wetness, world.sea_level)
    laid.streams = pressed.brooks
    return network.points(), network.describe(), pressed, uncut


def water_facts(known, laid, pressed=None):
    """What water.json says, of what is [known] of the rivers and the lakes, of the Streams [laid] and of the SmallLakes [pressed] into the ground."""
    small = {"small_lakes": pressed.describe()[0]} if pressed is not None else {}
    return known | {"stream_columns": streams.COLUMNS, "streams": laid.describe()} | small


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


def build(args, layout, world, ways, lakes, parser):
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
    # So that it is always of the same layout as the ground.
    build_world.write(world, layout, args.out)
    say("the coarse map is built")
    source = input_of(layout, args.tile)
    finished = finished_input(source, layout, ways, lakes)
    facts_path = os.path.join(folder, "ground.json")
    same = {"size": layout["size"], "tile": args.tile, "pixel": erode.PIXEL}
    facts = read_json(facts_path)
    if any(facts.get(key) != value for key, value in same.items()):
        # Tiles of another size have the same names: none of them can stay.
        facts = {}
        for path in glob.glob(tiles.height_path("*")) + glob.glob(tiles.eroded_path("*")) + glob.glob(os.path.join(folder, "drained_*.npy")) + glob.glob(os.path.join(folder, "wetness_*.npy")) + glob.glob(os.path.join(folder, "tile_*.jpg")):
            os.remove(path)
    facts = {"continent": "", "eroded": {}, "tiles": {}} | facts | same | {"input": finished, "sea_level": world.sea_level}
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
        with tempfile.TemporaryDirectory(prefix="shaped", dir=folder) as shaped:
            peak = max(peak, run_all(pool, shape_tile, names, lambda name: None, there, shaped))
            say("the tiles are joined, and have their coast, lakes and rivers")
            laid = lay_streams(world, erosion, tiles, shaped)
        say(f"{len(laid.streams)} brooks are laid")
        # All that are there: a brook of one goes on in the others.
        finish = [name for name in names if name in there]
        wetness, drained = laid.wetness(), laid.drained
        road_points, network, pressed, uncut = lay_roads(world, erosion, laid, wetness, ways, lakes)
        say(f"{len(network['roads'])} roads are laid, {sum(road['length'] for road in network['roads']) / 1000:.0f} km in all")
        for name in finish:
            tile_files.save(tiles.height_path(name), laid.ground[part_of(tiles, name)])
            for kind, values in (("drained", drained), ("wetness", wetness)):
                tile_files.save(os.path.join(folder, f"{kind}_{name}.npy"), values[part_of(tiles, name)])
            facts["tiles"][name] = finished
        climbs.write_uncut(folder, uncut, {name: part_of(tiles, name) for name in finish}, laid.ground, laid.drained, wetness)
        lines = [stream.line for stream in laid.streams]
        points, known = laid.points(), water_facts(erosion.waters.describe(), laid, pressed)
        shapes, ponds = pressed.describe()[1], pressed.ponds()
        if pressed.lakes:
            say(f"{len(pressed.lakes)} small lakes are pressed into it")
        for problem in pressed.problems:
            print(f"careful: {small_lakes.NAME}: {problem}")
        for problem in laid.lost:
            print(f"careful: no brook is near the place of \"{problem}\" in {os.path.basename(streams.SETTINGS)}")
        del laid, wetness, drained, uncut, pressed
        run_all(pool, draw_tile, finish, lambda name: None, lines, ponds)
    tile_files.save(os.path.join(folder, "streams.npy"), points)
    tile_files.save(os.path.join(folder, small_lakes.FILE), shapes)
    write_json(os.path.join(folder, "water.json"), known)
    tile_files.save(os.path.join(folder, "roads.npy"), road_points)
    write_json(os.path.join(folder, "roads.json"), network)
    write_json(facts_path, facts)
    ground_views.write_whole(tiles, erosion.waters, lines, ponds)
    render.write_previews(world, args.out, lines, build_world.roads_of(world, args.out), ponds=ponds)
    say(f"done, with {jobs} at once; at most {peak_gb():.1f} GB of memory for the whole continent, and {peak:.1f} GB for each tile")
    old = [name for name in names if facts["tiles"].get(name, finished) != finished]
    if old:
        print(f"{len(old)} other tiles are of an earlier layout or tool, and don't fit these: build them again too")
    print(f"Written to {folder}: {', '.join(asked) if args.only else f'{len(names)} tiles'}")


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
        world = terrain.World(layout, erode.COARSE)
    except layouts.LayoutError as error:
        for problem in error.problems:
            print(f"{PROG}: {args.spec}: {problem}", file=sys.stderr)
        return 1
    try:
        # Now, and not when all is eroded.
        streams.read_settings()
    except (OSError, ValueError, streams.SettingsError) as error:
        print(f"{PROG}: {streams.SETTINGS}: {error}", file=sys.stderr)
        return 1
    try:
        roads.read_settings()
    except (OSError, ValueError) as error:
        print(f"{PROG}: {roads.SETTINGS}: {error}", file=sys.stderr)
        return 1
    try:
        ways = climbs.beside(args.spec)
    except (OSError, ValueError) as error:
        print(f"{PROG}: {climbs.NAME}: {error}", file=sys.stderr)
        return 1
    try:
        lakes = small_lakes.beside(args.spec)
    except (OSError, ValueError) as error:
        print(f"{PROG}: {small_lakes.NAME}: {error}", file=sys.stderr)
        return 1
    if args.tile < 256 or args.tile % erode.COARSE or layout["size"] % args.tile:
        parser.error(f"--tile must be at least 256 and a multiple of {erode.COARSE:g}, and divide the world's {layout['size']:g} m")
    build(args, layout, world, ways, lakes, parser)
    return 0


if __name__ == "__main__":
    sys.exit(main())

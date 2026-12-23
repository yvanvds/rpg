#!/usr/bin/env python3
"""Compares ways to add detail to the coarse map of the world (#246;
docs/design/world-building.md, "Detail for the ground").

    P=~/.cache/rpg-worldgen/venv/bin/python     # the setup is in that chapter
    $P tools/worldgen/experiments/detail.py run            # every way, about 8 minutes
    $P tools/worldgen/experiments/detail.py run --way b    # one of them
    $P tools/worldgen/experiments/detail.py seams          # do tiles fit together?
    $P tools/worldgen/experiments/detail.py compare        # numbers and pictures
    $P tools/worldgen/experiments/detail.py compare --docs # and docs/images/terrain_detail_*.jpg

The ways: c is the coarse map with noise (the baseline), b is erosion
(erosion.py), and each a-<cells> is Terrain Diffusion (diffusion.py) with the
continent that many cells of the model wide. a-16-layout is a-16 with
everything wide taken from the coarse map again.

Each way writes to world_build/detail/<way>/ (gitignored): whole.npy, the
continent; mountains.npy and lowlands.npy, 2 x 2 km at 1 m a pixel; and
run.json, with the time and memory it took. Each runs in a process of its own,
so that the memory is its own.
"""

import argparse
import hashlib
import json
import os
import resource
import subprocess
import sys
import time

import numpy as np

import ground

OUT = os.path.join(ground.REPO, "world_build", "detail")
# How much noise Terrain Diffusion mixes into the height of the sketch. This is
# its --snr, which works the other way round than its name says: the lower, the
# closer the result follows the sketch.
SKETCH_NOISE = 0.02
# cells across, and how many times higher the model's world is than ours.
DIFFUSION = {"a-8": (8, 3.75), "a-16": (16, 7.5), "a-32": (32, 7.5)}
LAYOUT_REACH = 300.0  # metres: see diffusion.with_layout()
WAYS = ["c", "b", *DIFFUSION, "a-16-layout"]


def digest(*arrays):
    return hashlib.sha256(b"".join(a.tobytes() for a in arrays)).hexdigest()[:16]


def load(way, name):
    return np.load(os.path.join(OUT, way, name + ".npy"))


def make(way):
    """Runs one way in this process and writes what it made."""
    times, start = {}, time.perf_counter()

    def lap(name):
        nonlocal start
        times[name] = round(time.perf_counter() - start, 2)
        start = time.perf_counter()

    world = ground.coarse_world()
    lap("coarse map")
    facts = {}
    if way == "c":
        area = ground.whole(ground.WHOLE_PIXEL)
        coarse, source = world.height.astype(np.float32), ground.whole(ground.COARSE)
        height = ground.sample(coarse, source, area) + ground.fine_noise(world, area, 32.0)
        lap("whole")

        def part(area):
            return ground.sample(coarse, source, area) + ground.fine_noise(world, area, 32.0)
    elif way == "b":
        import erosion
        height = erosion.whole_world(world)
        lap("whole")

        def part(area):
            return erosion.part(world, height, area)
    else:
        import diffusion
        import torch
        name = way.removesuffix("-layout")
        cells, rise = DIFFUSION[name]
        if way != name:
            height = diffusion.with_layout(world, load(name, "whole"), LAYOUT_REACH)
        else:
            model = diffusion.Model(world, cells, rise, SKETCH_NOISE)
            lap("load model")
            height = model.whole_world()
            facts["vram_gb"] = round(torch.cuda.max_memory_allocated() / 1e9, 2)
            facts["vram_reserved_gb"] = round(torch.cuda.max_memory_reserved() / 1e9, 2)
        facts["game_metres_a_pixel"], facts["rise"] = ground.SIZE / height.shape[0], rise
        lap("whole")

        def part(area):
            return diffusion.part(world, height, area)
    crops = {}
    for name in ground.CROPS:
        crops[name] = part(ground.crop(name, 1.0))
        lap(name)
    os.makedirs(os.path.join(OUT, way), exist_ok=True)
    np.save(os.path.join(OUT, way, "whole.npy"), height)
    for name, crop in crops.items():
        np.save(os.path.join(OUT, way, name + ".npy"), crop)
    facts |= {"seconds": times, "ram_gb": round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1e6, 2),
              "digest": digest(height, *crops.values())}
    return facts


def run(ways, twice):
    for way in ways:
        found = []
        for _ in range(2 if twice else 1):
            result = subprocess.run([sys.executable, os.path.abspath(__file__), "one", "--way", way],
                                    stdout=subprocess.PIPE, text=True, check=True)
            found.append(json.loads(result.stdout.splitlines()[-1]))
        facts = found[-1]
        if twice:
            facts["same_twice"] = found[0]["digest"] == found[1]["digest"]
        with open(os.path.join(OUT, way, "run.json"), "w", encoding="utf-8") as f:
            json.dump(facts, f, indent=1)
        print(way, json.dumps(facts), flush=True)


def main():
    parser = argparse.ArgumentParser(description="Compares ways to add detail to the coarse map of the world.")
    parser.add_argument("job", choices=["run", "one", "seams", "compare"])
    parser.add_argument("--way", action="append", choices=WAYS, help="only this way (repeatable)")
    parser.add_argument("--twice", action="store_true", help="run each way twice and say whether the result is the same")
    parser.add_argument("--docs", action="store_true", help="write the pictures of the docs too")
    args = parser.parse_args()
    ways = args.way or WAYS
    if args.job == "one":
        print(json.dumps(make(ways[0])))
    elif args.job == "run":
        run(ways, args.twice)
    elif args.job == "seams":
        import seams
        seams.check(ways)
    else:
        import compare
        compare.compare(args.way or [w for w in WAYS if os.path.exists(os.path.join(OUT, w, "run.json"))], args.docs)


if __name__ == "__main__":
    main()

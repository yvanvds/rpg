#!/usr/bin/env python3
"""The Terrain3D trial (#247): can the addon carry the 16 x 16 km world?
The findings are in docs/design/world-building.md, "The ground in the game".

    tools/trials/terrain3d/trial.py setup                # download the addon into this folder, once
    tools/trials/terrain3d/trial.py world --spacing 2    # make the continent, as Terrain3D's files
    tools/trials/terrain3d/trial.py measure --spacing 2  # time and memory, and a picture of each view
    tools/trials/terrain3d/trial.py ground --spacing 2   # collision, heights and navigation
    tools/trials/terrain3d/trial.py edge --spacing 2     # walking and looking at 8 km from the origin
    tools/trials/terrain3d/trial.py own                  # our own terrain code, to compare with
    tools/trials/terrain3d/trial.py docs --spacing 2     # the pictures in docs/images/

This folder is a Godot project of its own, and has a .gdignore, so the game
never sees it. Nothing it downloads or builds is committed: the addon goes in
addons/, everything else in build/, with every result in build/results.json.
It needs numpy, an NVIDIA GPU and xvfb-run, and Pillow for `docs`.
"""

import argparse
import hashlib
import json
import os
import shutil
import signal
import subprocess
import sys
import time
import urllib.request
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.realpath(os.path.join(HERE, "..", "..", ".."))
BUILD = os.path.join(HERE, "build")
RELEASE = "https://github.com/TokisanGames/Terrain3D/releases/download/v1.1.0-stable/Terrain3D_v1.1.0-stable.zip"
SHA256 = "51b78bc758f5759cbc8eaaab14e5cf4e8661717e265fdd760f5abf945f15b243"
REGION_METRES = 512


def fail(message):
    sys.exit(f"trial.py: {message}")


def godot(script, *args, display=False, flags=(), project=HERE, timeout=1200):
    """Runs a script and returns the results it reports, {step: result}."""
    command = ["godot", *flags, "--path", project, "-s", script, "--", *map(str, args)]
    if display:
        command[1:1] = ["--resolution", "1920x1080"]
        command = ["xvfb-run", "-a", "-s", "-screen 0 1920x1080x24", *command]
    else:
        command[1:1] = ["--headless"]
    os.makedirs(BUILD, exist_ok=True)
    log = os.path.join(BUILD, os.path.basename(script) + ".log")
    with open(log, "w") as out:
        # A script that fails never quits, so the time limit ends it.
        process = subprocess.Popen(command, stdout=out, stderr=subprocess.STDOUT, start_new_session=True)
        end, broken = time.monotonic() + timeout, False
        try:
            while process.poll() is None and time.monotonic() < end and not broken:
                time.sleep(0.5)
                with open(log) as so_far:
                    said = so_far.read()
                broken = "SCRIPT ERROR" in said or "handle_crash" in said
        finally:
            if process.poll() is None:
                os.killpg(process.pid, signal.SIGTERM)
                process.wait()
                broken = True
    results = {}
    with open(log) as lines:
        for line in lines:
            if line.startswith("RESULT "):
                found = json.loads(line[7:])
                results[found["step"]] = found["result"]
    if broken or process.returncode != 0:
        fail(f"{script} failed: see {log}")
    return results


def keep(name, results):
    """Adds results to build/results.json, and prints them."""
    path = os.path.join(BUILD, "results.json")
    kept = {}
    if os.path.exists(path):
        with open(path) as f:
            kept = json.load(f)
    kept.setdefault(name, {}).update(results)
    with open(path, "w") as f:
        json.dump(kept, f, indent=1)
    print(name, json.dumps(results, indent=1))


def setup(_args):
    if not os.path.isdir(os.path.join(HERE, "addons", "terrain_3d")):
        os.makedirs(BUILD, exist_ok=True)
        archive = os.path.join(BUILD, "terrain3d.zip")
        urllib.request.urlretrieve(RELEASE, archive)
        with open(archive, "rb") as f:
            if hashlib.sha256(f.read()).hexdigest() != SHA256:
                fail("the download is not the release this trial was made with")
        with zipfile.ZipFile(archive) as z:
            z.extractall(HERE, [name for name in z.namelist() if name.startswith("addons/")])
    subprocess.run(["godot", "--headless", "--path", HERE, "--import"], check=True, stdout=subprocess.DEVNULL)


def world_name(spacing):
    return f"{spacing:g}m"


def world(args):
    import make_world

    name = world_name(args.spacing)
    textures = os.path.join(BUILD, "textures")
    if not os.path.isdir(textures):
        make_world.make_textures(textures)
    raw = os.path.join(BUILD, f"raw_{name}")
    start = time.monotonic()
    kept, possible = make_world.make_world(raw, args.spacing, round(REGION_METRES / args.spacing))
    made = {"make": {"seconds": time.monotonic() - start, "regions": kept, "possible": possible}}
    start = time.monotonic()
    made.update(godot("import_world.gd", raw, textures, f"res://build/world_{name}"))
    made["import"]["whole_run_s"] = time.monotonic() - start
    shutil.rmtree(raw)
    keep(name, made)


def measure(args):
    name = world_name(args.spacing)
    pictures = os.path.join(BUILD, f"pictures_{name}")
    os.makedirs(pictures, exist_ok=True)
    keep(name, godot("measure.gd", f"res://build/world_{name}", args.spacing, pictures, display=True))


def ground(args):
    name = world_name(args.spacing)
    keep(name, godot("ground.gd", f"res://build/world_{name}", args.spacing, flags=["--fixed-fps", "60"]))


def edge(args):
    name = world_name(args.spacing)
    pictures = os.path.join(BUILD, f"pictures_{name}")
    os.makedirs(pictures, exist_ok=True)
    keep(name, godot("edge.gd", f"res://build/world_{name}", args.spacing, pictures, display=True))


def own(_args):
    keep("own", godot(os.path.join(HERE, "own.gd"), project=REPO))


def docs(args):
    """The four views, and the same ground near the origin and 8 km from it."""
    from PIL import Image

    pictures = os.path.join(BUILD, f"pictures_{world_name(args.spacing)}")
    for name, tiles in (("terrain3d_views", ["peak", "valley", "coast", "corner"]),
                        ("terrain3d_edge", ["edge_near", "edge_far"])):
        sheet = Image.new("RGB", (1600, 450 * (len(tiles) // 2)))
        for i, tile in enumerate(tiles):
            picture = Image.open(os.path.join(pictures, tile + ".png")).convert("RGB").resize((800, 450), Image.LANCZOS)
            sheet.paste(picture, (800 * (i % 2), 450 * (i // 2)))
        sheet.save(os.path.join(REPO, "docs", "images", name + ".jpg"), quality=85)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    steps = parser.add_subparsers(dest="step", required=True)
    for step in (setup, world, measure, ground, edge, own, docs):
        sub = steps.add_parser(step.__name__)
        sub.set_defaults(run=step)
        if step in (world, measure, ground, edge, docs):
            sub.add_argument("--spacing", type=float, choices=(1, 2), default=2, help="metres between vertices")
    args = parser.parse_args()
    # So that the Godot it started ends with it.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    args.run(args)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Puts the houses of the towns in the built world (#493; docs/design/world-building.md, "The towns").

    tools/worldgen/build_fields.py       # first: all that a house may not stand in
    tools/worldgen/build_towns.py        # then this: world_build/towns/
    tools/worldgen/build_towns.py --only x2z4     # only the towns of which something stands in that tile of the ground (repeatable); the others stay as they are
    tools/worldgen/build_regions.py      # and, when it says that it dug: the ground
    tools/worldgen/build_meadows.py

data/world/towns/<settlement>.json says which house of assets/houses/ stands where, and which way it faces. This works out how high it stands on the ground that is there, and digs a little of that away where
it has to (towns.py); it moves nothing, and stops when a house would stand in a tree, a rock, a road, water, a field or another house. It writes in world_build/towns/:

- for each house of assets/houses/ that stands somewhere, <house>_afar.scn, <house>_outside.scn, <house>_inside.scn and <house>.json (finish_towns.gd);
- for each town, <town>.json: what stands where, how high, and turned how far; and <town>_dug.bin: how much lower the ground is made;
- for each that needs them, <id>_foot.scn: the stones under its walls and the steps before its doors.

And towns.json, which is written last: which towns there are, on which ground, and from which files the houses came. The game reads it all (scripts/world/towns.gd). Without any file of a town there is no
world_build/towns/, and the world is as it was.

It takes some 4 s for a house that is new or has changed, and 5 s for the rest.
"""

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time

import ground_env

PROG = "build_towns.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402

import build_fields  # noqa: E402
import build_trees  # noqa: E402
import farmland  # noqa: E402
import grids  # noqa: E402
import some_tiles  # noqa: E402
import stands  # noqa: E402
import towns  # noqa: E402

REPO = towns.REPO
HOUSES = os.path.join(REPO, "assets", "houses")
# What decides on the parts of a house, beside the house itself.
CUTTERS = [os.path.join(REPO, "tools", "houses", "house_parts.gd"), os.path.join(REPO, "tools", "worldgen", "finish_towns.gd")]
MARGIN = 24.0  # metres round the houses of a town in which its ground is looked at


class NotFinished(Exception):
    """Godot could not make the houses: with what it printed."""


def finish(godot, *args):
    done = subprocess.run([godot, "--headless", "--path", REPO, "-s", "res://tools/worldgen/finish_towns.gd", "--", *args], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    if done.returncode or "FINISHED" not in done.stdout:
        raise NotFinished(f"{done.stdout}\nGodot could not make the houses, and exited with {done.returncode}. When it can't load a texture or a model, run `godot --headless --import` first, and then this again")


def stamp_of(house, houses):
    """Which file a house is cut from, and by what."""
    path = os.path.join(houses, f"{house}.scn")
    if not os.path.exists(path):
        raise stands.SettingsError(f"there is no house {house} in {houses}")
    about = hashlib.md5()
    for one in [path, os.path.join(REPO, "data", "houses", f"{house}.json"), *CUTTERS]:
        if os.path.exists(one):
            with open(one, "rb") as f:
                about.update(f.read())
    return about.hexdigest()


def ground_of(some, tiles):
    """The grid of whole places of the ground round those houses of the settings."""
    at = np.array([one["at"] for one in some], float)
    low, high = at.min(axis=0) - 20.0 - MARGIN, at.max(axis=0) + 20.0 + MARGIN
    side, half = float(np.ceil(np.max(high - low) / 16.0) * 16.0), tiles.size / 2
    low = np.clip(np.floor(low / 16.0) * 16.0, -half, half - side)
    return grids.Grid(low[0], low[1], tiles.pixel, int(side / tiles.pixel) + 1)


def in_the_way(house, others, dug, ground, there, fields):
    """What a house would stand in, in words, or "": with what lies where the ground is [dug] away for it."""

    def near(points, more, what):
        """Whether one of the [points], each x, z and a radius, is nearer than so much."""
        points = np.asarray(points, float).reshape(-1, 3)
        points = points[np.hypot(*(points[:, :2] - house.place.at).T) < 40.0]
        if not len(points):
            return ""
        away = towns.away(house.outlines, points[:, 0], points[:, 1]) - points[:, 2]
        lost = farmland.at_places(ground, dug, points[:, 0], points[:, 1]) < -0.05
        for i in np.flatnonzero((away < more) | lost):
            return f"{what} at {points[i, 0]:.1f}, {points[i, 1]:.1f}" + ("" if away[i] < more else ", where the ground is dug away for it")
        return ""

    def along(lines):
        dense = [farmland._dense(np.asarray(line, float)[:, :3], 0.5) for line in lines if len(line) > 1]
        points = np.concatenate([np.zeros((0, 3)), *dense])
        return points * (1.0, 1.0, 0.5)

    trees, rocks = there.standing(lambda x, z: np.hypot(x - house.place.at[0], z - house.place.at[1]) < 40.0)
    # The room of a tree is for its crown, and that can be over a roof's edge.
    trees = trees * (1.0, 1.0, 0.5)
    things = [[one["at"][0], one["at"][2], max(one.get("long", 1.0), one.get("wide", 1.0)) / 2] for about, *_ in fields.farms for one in about["things"]]
    for points, more, what in ((along(there.roads), towns.OFF["road"], "a road"), (along(there.water), towns.OFF["water"], "the water"), (along(fields.paths()), towns.OFF["path"], "a footpath"),
                               (trees, towns.OFF["tree"], "a tree"), (rocks, towns.OFF["rock"], "a rock"), (things, towns.OFF["rock"], "what stands between the fields")):
        found = near(points, more, what)
        if found:
            return found
    x, z = ground.places()
    close = house.away < towns.OFF["field"]
    if fields.beside(x[close], z[close]).any():
        return "a field"
    for other in others:
        corners = np.concatenate([farmland._dense(np.column_stack([polygon, np.zeros(len(polygon))])[[*range(len(polygon)), 0]], 0.3) for polygon in other.outlines])
        if towns.away(house.outlines, corners[:, 0], corners[:, 1]).min() < towns.OFF["house"]:
            return f"the house {other.id}"
    return ""


def build(world, layout, settings, houses, forests, godot, only=None):
    start = time.perf_counter()

    def say(text):
        print(f"{time.perf_counter() - start:6.0f} s  {text}", flush=True)

    there = build_fields.World(world, layout, forests)
    standing = towns.read_settings(settings, there.places)
    out = os.path.join(world, "towns")
    before = some_tiles.read_json(os.path.join(out, "towns.json"))
    dug_before = before is not None and bool(before.get("dug"))
    if not standing:
        shutil.rmtree(out, ignore_errors=True)
        say("no town has a file, so nothing stands anywhere" + (": build the regions and the meadows again, because the ground was dug" if dug_before else ""))
        return 0
    if before is not None and before["ground"] != there.ground["input"]:
        before = None
    some, _ = some_tiles.of(only, world, "towns/towns.json", "houses", PROG) if only and before is not None else (None, None)
    fields = farmland.Built(world, there.ground["input"])
    tiles = farmland.Dug(there.tiles, fields)
    again = []
    for id, ones in standing.items():
        if not ones:
            raise stands.SettingsError(f"{id}.json has no houses: a town without them needs no file")
        for one in ones:
            if np.hypot(*(np.array(one["at"]) - there.places[id]["at"])) > there.places[id].get("radius", 100.0):
                raise stands.SettingsError(f"{one['id']} stands outside the land of {id}")
        if some is None or id not in before["towns"] or some.reach(ground_of(ones, tiles)):
            again.append(id)

    os.makedirs(out, exist_ok=True)
    stamps = {kind: stamp_of(kind, houses) for kind in sorted({one["house"] for ones in standing.values() for one in ones})}
    were = before["houses"] if before is not None else {}
    new = [kind for kind, stamp in stamps.items() if were.get(kind) != stamp or not os.path.exists(os.path.join(out, f"{kind}.json"))]
    if new:
        finish(godot, "cut", out, *new)
        say(f"cut {', '.join(new)}")

    laid = {}
    for id in again:
        ground = ground_of(standing[id], tiles)
        height = np.nan_to_num(tiles.read(ground), nan=-1000.0)
        placed = []
        for one in standing[id]:
            with open(os.path.join(out, f"{one['house']}.json"), encoding="utf-8") as f:
                house = towns.House(one, json.load(f), ground, height)
            if house.dug.min() < -towns.MOST_DUG:
                raise stands.SettingsError(f"{house.id}: the ground falls {house.falls:.1f} m under it, and {-house.dug.min():.1f} m would have to be dug away: move it, or turn it")
            stops = in_the_way(house, placed, house.dug, ground, there, fields)
            if stops:
                raise stands.SettingsError(f"{house.id} can't stand there: it would be in {stops}")
            say(f"{house.id} stands in {id}, {house.level:.2f} m high; the ground falls {house.falls:.2f} m under it" + (f", and {-house.dug.min():.2f} m of it is dug away" if house.dug.min() < 0 else ""))
            placed.append(house)
        laid[id] = placed, ground, height, np.min([house.dug for house in placed], axis=0).astype("<f4")

    # All can stand where they should: only now what was there goes. Until this is whole, there is nothing.
    if os.path.exists(os.path.join(out, "towns.json")):
        os.remove(os.path.join(out, "towns.json"))
    feet, dug_now = [], {id for id in (before or {}).get("dug", []) if id in standing and id not in again}
    changed = any(id not in standing for id in (before or {}).get("dug", []))
    for id, (placed, ground, height, dug) in laid.items():
        path = os.path.join(out, f"{id}_dug.bin")
        were_dug = np.fromfile(path, "<f4") if os.path.exists(path) else np.zeros(1, "<f4")
        # A map of another size is another place too.
        changed |= bool(dug.min() < 0 or were_dug.min() < 0) and not np.array_equal(dug.ravel(), were_dug)
        if dug.min() < 0:
            dug_now.add(id)
        dug.tofile(path)
        feet += [{"name": house.id, "house": house.kind, "seed": i + 1, "ground": house.ground_round(ground, height + dug)} for i, house in enumerate(placed)]
        with open(os.path.join(out, f"{id}.json"), "w", encoding="utf-8") as f:
            json.dump({"id": id, "ground": {"x": ground.x0, "z": ground.z0, "cell": ground.pixel, "count": ground.count}, "houses": [
                {"id": house.id, "house": house.kind, "at": [float(house.place.at[0]), round(float(house.level), 3), float(house.place.at[1])], "turn": round(float(house.place.turn), 5)} for house in placed]}, f, indent=1)
            f.write("\n")
    known = {one["id"] for ones in standing.values() for one in ones}
    for name in os.listdir(out):
        if name.endswith("_foot.scn") and (name[:-9] not in known or name[:-9] in {foot["name"] for foot in feet}):
            os.remove(os.path.join(out, name))
    listed = os.path.join(out, "feet.json")
    with open(listed, "w", encoding="utf-8") as f:
        json.dump(feet, f)
    if feet:
        finish(godot, "foot", out, listed)
    os.remove(listed)
    # What is left of what stands nowhere any more.
    kept = {f"{id}{end}" for id in standing for end in (".json", "_dug.bin")} | {f"{kind}{end}" for kind in stamps for end in (".json", "_afar.scn", "_outside.scn", "_inside.scn")}
    for name in os.listdir(out):
        if name not in kept and not name.endswith("_foot.scn"):
            os.remove(os.path.join(out, name))
    with open(os.path.join(out, "towns.json.part"), "w", encoding="utf-8") as f:
        json.dump({"ground": there.ground["input"], "towns": list(standing), "dug": sorted(dug_now), "houses": stamps}, f, indent=1)
        f.write("\n")
    os.replace(os.path.join(out, "towns.json.part"), os.path.join(out, "towns.json"))
    say(f"written to {out}" + (". What is dug changed: build the regions and the meadows again" if changed else ". The ground is as it was, so nothing else has to be built again"))
    return 0


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Puts the houses of the towns in the built world.")
    parser.add_argument("--world", default=os.path.join(REPO, "world_build"), help="where the ground is built; it writes in its towns/")
    parser.add_argument("--layout", default=os.path.join(build_trees.WORLD_DATA, "layout.json"), help="the layout, with its settlements")
    parser.add_argument("--towns", default=towns.SETTINGS, help="the folder with the file of each town")
    parser.add_argument("--houses", default=HOUSES, help="the folder with the houses that tools/generate_houses.gd built")
    parser.add_argument("--forests", default=stands.SETTINGS, help="how much room each kind of tree needs")
    parser.add_argument("--godot", default="godot", help="the Godot that cuts the houses")
    some_tiles.add_to(parser)
    args = parser.parse_args()
    try:
        return build(os.path.abspath(args.world), args.layout, args.towns, args.houses, args.forests, args.godot, args.only)
    except (stands.SettingsError, NotFinished) as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 2
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole world in {args.world} (run build_ground.py and what comes after it first): {error!r}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

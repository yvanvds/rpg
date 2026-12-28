#!/usr/bin/env python3
"""Puts the mushrooms, the crystals and the ice on the built ground (#419; docs/design/world-building.md, "Mushrooms, crystals and ice").

    tools/worldgen/build_trees.py        # first: the forests, on the detailed ground
    tools/worldgen/build_rocks.py        # and the rocks
    tools/worldgen/build_wonders.py      # then this: world_build/wonders/
    tools/worldgen/check_wonders.py      # and check them

data/world/wonders.json says which there are, where and how many; wonders.py places them, between the trees, the dead wood and the rocks that are there, none of which it moves. So
run it again after build_trees.py or build_rocks.py: a forest that has got trees gets its own then. How large each kind is, is in assets/wonders/sizes.json, which
tools/generate_wonders.gd writes. For the brackets on the trunks it needs Godot. It writes in world_build/wonders/:

- wonders.bin: where which stand, square by square, and the numbers of each, as rocks.bin has them (build_rocks.py);
- wonders.json: what is in them, the places put there by hand, and which ground and which trees it was made for. It is written last.

It is an output, and not committed. It needs what build_ground.py needs.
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

PROG = "build_wonders.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

import build_rocks  # noqa: E402
import build_trees  # noqa: E402
import fallen  # noqa: E402
import forest_parts  # noqa: E402
import glades  # noqa: E402
import grids  # noqa: E402
import rocks  # noqa: E402
import stands  # noqa: E402
import wonders  # noqa: E402

CELL = 64.0  # metres along a square of the file
SMALL = 0.7  # metres: what covers less stands right up to the trunks and the stones
AT_TRUNK = 0.42  # the share of the free ground of a tree that is its foot
BEFORE_HOLLOW = 2.6  # metres round a hollow tree that stay free, beside its own room
NEXT = 10  # how many of the trees and stones round a place are looked at


class Builder(build_rocks.Builder):
    """As that of the rocks, which says where one can lie; but in the forests too, between what is there."""

    what = "mushrooms, crystals and pieces of ice"

    def __init__(self, world, layout, caves, forests, settings, what_fell, trees):
        super().__init__(world, layout, caves, forests, settings)
        self.parts, self.glades = forest_parts.read(world) or forest_parts.Parts([], {}, []), glades.read(world) or glades.Glades([], [], [])
        self.regions = wonders.Regions(settings, self.layout, self.off_coast, self.parts, self.glades)
        self.fallen_settings = fallen.read_settings(what_fell)
        with open(trees, encoding="utf-8") as f:
            free = {name: kind["free"] for name, kind in json.load(f)["kinds"].items()}
        self.wood = read_wood(world, self.ground["input"])
        at, small, large = [np.zeros((0, 2))], [np.zeros(0)], [np.zeros(0)]

        def there(places, nearly, wholly):
            at.append(places)
            small.append(np.broadcast_to(nearly, len(places)))
            large.append(np.broadcast_to(wholly, len(places)))

        if self.wood is not None:
            (names, kind, numbers), (fallen_names, fallen_kind, lying) = self.wood[:2]
            wide = np.array([free[name] for name in names])[kind] * numbers[:, 4]
            there(numbers[:, [0, 2]], AT_TRUNK * wide, wide)
            starts, ends, wide, _ = fallen.lines(fallen_kind, lying, {name: self.fallen_settings["kinds"][name] for name in fallen_names})
            for share in np.linspace(0.0, 1.0, 13):
                there(starts + share * (ends - starts), wide + 0.1, wide + 0.5)
            hollow = np.array([[one["x"], one["z"], one["wide"]] for one in self.wood[2]]).reshape(-1, 3)
            there(hollow[:, :2], hollow[:, 2] + BEFORE_HOLLOW, hollow[:, 2] + BEFORE_HOLLOW)
        for circles, wide in circles_of_rocks(world):
            there(circles, wide + 0.05, wide + 1.0)
        self.taken = cKDTree(np.concatenate(at)) if sum(len(some) for some in at) else None
        self.nearly, self.wholly = np.concatenate(small), np.concatenate(large)

    def clear(self, number):
        return self.settings["places"][-1 - number]["clear"]

    def can_lie(self, land, x, z, free, in_sea):
        good = self.may_stand(land, x, z, free)
        if self.taken is not None and len(x):
            away, which = self.taken.query(np.column_stack([x, z]), k=min(NEXT, self.taken.n))
            away, which = away.reshape(len(x), -1), which.reshape(len(x), -1)
            free = np.broadcast_to(free, len(x))
            wide = np.where(free[:, None] < SMALL, self.nearly[which], self.wholly[which])
            good &= (away > wide + free[:, None]).all(axis=1)
        return good


def read_wood(world, ground):
    """The trees that stand on that [ground] and what fell there, each as its kinds, the number of the kind of each and its numbers; and the hollow ones. None without trees."""
    folder = os.path.join(world, "trees")
    if build_rocks.trees_of(world, ground) is None:
        return None
    with open(os.path.join(folder, "trees.json"), encoding="utf-8") as f:
        facts = json.load(f)
    found = []
    for name, about, many in (("trees.bin", facts, build_rocks.TREE_NUMBERS), ("fallen.bin", facts.get("fallen") or {"squares": 0, "kinds": []}, fallen.NUMBERS)):
        with open(os.path.join(folder, name), "rb") as f:
            table = np.frombuffer(f.read(4 * 6 * int(about["squares"])), "<i4").reshape(-1, 6)
            numbers = np.frombuffer(f.read(), "<f4").reshape(-1, many).astype(np.float64)
        kind = np.zeros(len(numbers), np.int64)
        for _, _, one, _, first, count in table:
            kind[first:first + count] = one
        found.append((about["kinds"], kind, numbers))
    return (*found, facts.get("hollows", []))


def circles_of_rocks(world):
    """What the rocks of build_rocks.py cover: circles, and how wide each is."""
    path = os.path.join(world, "rocks", "rocks.json")
    if not os.path.exists(path):
        return
    with open(path, encoding="utf-8") as f:
        facts = json.load(f)
    with open(os.path.join(world, "rocks", "rocks.bin"), "rb") as f:
        table = np.frombuffer(f.read(4 * 6 * facts["squares"]), "<i4").reshape(-1, 6)
        numbers = np.frombuffer(f.read(), "<f4").reshape(-1, rocks.NUMBERS).astype(np.float64)
    about = rocks.read_settings()["kinds"]
    y, z, w = numbers[:, 5], numbers[:, 6], numbers[:, 7]
    ways = np.arctan2(2.0 * (numbers[:, 4] * z - y * w), 1.0 - 2.0 * (y * y + z * z))
    for _, _, kind, _, first, count in table:
        at, wide = about[facts["kinds"][kind]]["covers"]
        some = np.s_[first:first + count]
        c, s = np.cos(ways[some])[:, None], np.sin(ways[some])[:, None]
        size = numbers[some, 3][:, None]
        circles = np.stack([numbers[some, 0][:, None] + size * (at[:, 0] * c - at[:, 1] * s), numbers[some, 2][:, None] + size * (at[:, 0] * s + at[:, 1] * c)], axis=-1)
        yield circles.reshape(-1, 2), np.repeat(wide * numbers[some, 3], len(at))


def signature(world):
    """Which trees these stand between, and grow on: as WonderField works it out too."""
    path = os.path.join(world, "trees", "trees.json")
    if not os.path.exists(path):
        return ""
    with open(path, "rb") as f:
        return hashlib.md5(f.read()).hexdigest()


def _brackets(builder, world, out, godot):
    """The brackets on the trunks: the names of their kinds, and their numbers."""
    settings = {**builder.settings, "wood": builder.fallen_settings["kinds"]}
    kinds, sizes, looks = wonders.tries(settings, builder.regions, builder.wood[:2]) if builder.wood is not None else ([], np.zeros(0), np.zeros((0, wonders.OF_WOOD)))
    if not kinds:
        return [], np.zeros((0, rocks.NUMBERS))
    raw = os.path.join(out, "raw")
    os.makedirs(raw)
    with open(os.path.join(raw, "tries.raw"), "wb") as f:
        f.write(looks.astype("<f4").tobytes())
    done = subprocess.run([godot, "--headless", "--path", build_trees.REPO, "-s", "res://tools/worldgen/place_on_wood.gd", "--", world, raw],
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    if done.returncode or "FINISHED" not in done.stdout:
        raise RuntimeError(f"{done.stdout}\nGodot could not find the bark, and exited with {done.returncode}")
    found = np.fromfile(os.path.join(raw, "found.raw"), "<f4").reshape(-1, 6).astype(np.float64)
    shutil.rmtree(raw)
    good = np.abs(found).sum(axis=1) > 0.0
    return [kind for kind, is_good in zip(kinds, good) if is_good], wonders.on_wood(kinds, sizes[good], found[good], settings, looks[good, 7])


def build(world, layout, caves, forests, jobs, what, what_fell, godot):
    start = time.perf_counter()

    def say(text):
        print(f"{time.perf_counter() - start:6.0f} s  {text}", flush=True)

    settings = wonders.read_settings(what)
    builder = Builder(world, layout, caves, forests, settings, what_fell, forests)
    pixel = builder.tiles.pixel

    def land_at(x, z):
        return builder.land(grids.Grid(round(x / pixel) * pixel - 64.0, round(z / pixel) * pixel - 64.0, pixel, round(128.0 / pixel) + 1))

    if not np.isnan(builder.tiles.read(grids.Grid(-builder.tiles.size / 2, -builder.tiles.size / 2, builder.tiles.side / 2, 2 * builder.tiles.across + 1))).all():
        # In a part of the world there are only those that are on it.
        def is_there(place):
            x, z = (round(some / pixel) * pixel - 64.0 for some in place["pieces"][0]["at"])
            return not np.isnan(builder.tiles.read(grids.Grid(x, z, pixel, round(128.0 / pixel) + 1))).any()
        settings["places"] = [place for place in settings["places"] if is_there(place)]
    builder.landmarks = wonders.places(settings, land_at, builder.can_lie)
    out = os.path.join(world, "wonders")
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out)
    names = list(settings["kinds"])
    kinds, numbers = build_rocks.everything(builder, jobs, say)
    of_wood, brackets = _brackets(builder, world, out, godot)
    say(f"{len(of_wood)} brackets on trunks")
    kinds, numbers = np.concatenate([kinds, np.array([names.index(kind) for kind in of_wood], np.int64)]), np.concatenate([numbers, brackets])
    numbers, table = build_trees.squares_of(kinds, numbers, np.zeros(len(kinds), np.int64), CELL)
    with open(os.path.join(out, "wonders.bin"), "wb") as f:
        f.write(table.astype("<i4").tobytes() + numbers.astype("<f4").tobytes())
    seen = []
    for place in settings["places"]:
        at = place["pieces"][0]["at"]
        seen.append({"id": place["id"], "name": place["name"], "kind": place["pieces"][0]["kind"], "at": at, "from": place["from"],
                     "look": round(float(np.degrees(np.arctan2(at[0] - place["from"][0], place["from"][1] - at[1]))) % 360.0, 1)})
    with open(os.path.join(out, "wonders.json"), "w", encoding="utf-8") as f:
        json.dump({"ground": builder.ground["input"], "trees": signature(world), "cell": CELL, "count": len(numbers), "squares": len(table), "kinds": names, "landmarks": seen}, f, indent=1)
        f.write("\n")
    say(f"written to {out}: {len(numbers)} in {len(np.unique(table[:, :2], axis=0))} squares, {os.path.getsize(os.path.join(out, 'wonders.bin')) / 1e6:.1f} MB")
    return 0


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Puts the mushrooms, the crystals and the ice on the built ground.")
    parser.add_argument("--world", default=os.path.join(build_trees.REPO, "world_build"), help="where the ground is built; they go in its wonders/")
    parser.add_argument("--layout", default=os.path.join(build_trees.WORLD_DATA, "layout.json"), help="the layout, with its settlements")
    parser.add_argument("--caves", default=os.path.join(build_trees.WORLD_DATA, "caves.json"))
    parser.add_argument("--forests", default=stands.SETTINGS, help="which forests have trees")
    parser.add_argument("--fallen", default=fallen.SETTINGS, help="which dead wood there is")
    parser.add_argument("--wonders", default=wonders.SETTINGS, help="what there is, where")
    parser.add_argument("--jobs", type=int, default=min(8, os.cpu_count()), help="how many pieces of the continent at once (default 8)")
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    try:
        return build(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.jobs, args.wonders, args.fallen, args.godot)
    except (stands.SettingsError, RuntimeError) as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 2
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole ground in {args.world} (run build_ground.py and build_trees.py first): {error!r}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

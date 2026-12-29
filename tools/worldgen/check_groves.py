#!/usr/bin/env python3
"""Checks the trees outside the forests that build_groves.py placed (#414; docs/design/world-building.md, "The trees of the open land"), on the whole continent.

    tools/worldgen/check_groves.py [--world DIR]

It reads the files as the game does, and goes over every one: none may float or be buried, stand on a road, in water, in a settlement or the mouth of a cave, in the closed wood or a felled ground of a forest, or in the trunk of another; and
the trees of the forests have to be there all as build_trees.py left them. It says how many trees and which places there are in each region, how far one is from a small wood in the open
land, and exits 1 when something is wrong.
"""

import argparse
import json
import os
import sys

import ground_env

PROG = "check_groves.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

import build_groves  # noqa: E402
import build_rocks  # noqa: E402
import build_trees  # noqa: E402
import check_rocks  # noqa: E402
import fallen  # noqa: E402
import groves  # noqa: E402
import meadows  # noqa: E402
import rocks  # noqa: E402
import stands  # noqa: E402

FLOATS = 0.02  # metres that a tree can stand above the ground
SUNK = 2.5  # and in it: on the steepest slope the roots of the widest go in so deep, or they would show on the lower side
OPEN = ("grassland", "plains", "heath")  # the land in which one is never far from a small wood
IN_SIGHT = 400.0  # metres
MOSTLY = 0.6  # of that land has one so near


def read(folder):
    """The facts of the finished trees, and of each: the number of its kind, of its forest or region, and x, height, z and its size."""
    with open(os.path.join(folder, "trees.json"), encoding="utf-8") as f:
        facts = json.load(f)
    with open(os.path.join(folder, "trees.bin"), "rb") as f:
        table = np.frombuffer(f.read(4 * 6 * int(facts["squares"])), "<i4").reshape(-1, 6)
        numbers = np.frombuffer(f.read(), "<f4").reshape(-1, build_rocks.TREE_NUMBERS).astype(np.float64)
    return facts, np.repeat(table[:, 2], table[:, 5]), np.repeat(table[:, 3], table[:, 5]), numbers[:, [0, 1, 2, 4]]


def check(world, layout, caves, forests, what, which_meadows):
    facts, kind, of, numbers = read(os.path.join(world, "trees"))
    before = build_groves.read_forests(os.path.join(world, "trees", "raw"))[0]
    with open(os.path.join(world, "groves", "groves.json"), encoding="utf-8") as f:
        places = json.load(f)
    with open(forests, encoding="utf-8") as f:
        of_forests = json.load(f)
    kinds = {name: {**stands.KIND, **about} for name, about in of_forests["kinds"].items()}
    settings = groves.read_settings(kinds, of_forests["forests"], meadows.read_settings(which_meadows)["regions"], fallen.read_settings()["sets"], what)
    builder = build_groves.Builder(world, layout, caves, settings, kinds, None, of_forests["forests"])
    if places["ground"] != builder.ground["input"] or facts["ground"] != builder.ground["input"]:
        return ["the trees are of an earlier ground: run build_trees.py and build_groves.py"]
    mine = of >= len(before["forests"])
    problems = []
    if int((~mine).sum()) != before["count"]:
        problems.append(f"{int((~mine).sum())} trees in the forests, and not the {before['count']} of build_trees.py")
    if int(mine.sum()) != places["count"]:
        problems.append(f"{int(mine.sum())} trees outside them, and not the {places['count']} of build_groves.py")
    names = list(kinds)
    free = np.array([one["free"] for one in kinds.values()])[kind] * numbers[:, 3]
    x, y, z = numbers[mine, :3].T
    own, room, region = kind[mine], free[mine], of[mine]

    def none(which, text):
        some = np.flatnonzero(which)
        if len(some):
            problems.append(f"{len(some)} trees {text}: " + ", ".join(f"{names[own[i]]} at {x[i]:.0f}, {z[i]:.0f}" for i in some[:4]))

    ground = check_rocks.Heights(builder.tiles).at(x, z)
    none(y - ground > FLOATS, "float")
    none(ground - y > SUNK, "are buried")
    none(builder.roads.beside(x, z, 8.0) < room, "stand on a road")
    none(builder.water.beside(x, z, 8.0) < room, "stand in a river or a brook")
    none(ground < np.maximum(builder.painter.lake_level_at(x, z), builder.painter.sea_level), "stand in a lake or the sea")
    grown = {name for one in settings["by_hand"] for name in one.get("in", ())}
    for place in builder.layout.get("settlements", []):
        if place.get("underground") or place["id"] in grown:
            continue
        inside = rocks.inside_outline(x, z, place["outline"]) > 0.0 if "outline" in place else np.hypot(x - place["at"][0], z - place["at"][1]) < place["radius"]
        none(inside, f"stand in {place['id']}")
    for cave in builder.caves:
        none(np.hypot(x - cave["mouth"][0], z - cave["mouth"][1]) < build_trees.BY_CAVE, "stand at the mouth of a cave")
    none(~builder.is_free(x, z), "stand in a forest that is not open there, or where people cleared it")
    away = cKDTree(numbers[:, [0, 2]]).query(np.column_stack([x, z]), k=2)[0][:, 1]
    none(away < 0.35, "stand in the trunk of another")

    print(f"{int(mine.sum())} trees and bushes outside the forests")
    for number in range(len(before["forests"]), len(facts["forests"])):
        id, some = facts["forests"][number]["id"], region == number
        listed = [one["what"] for one in places["places"] if one["region"] == id]
        print(f"  {id}: {int(some.sum())}; " + ", ".join(f"{listed.count(one)} {one}" for one in sorted(set(listed))))
    woods = np.array([(one["x"], one["z"]) for one in places["places"] if one["what"] == "wood"])
    with open(os.path.join(world, "map.json"), encoding="utf-8") as f:
        coarse = json.load(f)
    pixel, open_land = coarse["pixel"], np.isin(np.load(os.path.join(world, "biome.npy")), [coarse["biomes"].index(name) for name in OPEN])
    if len(woods) and open_land.any():
        rows, columns = np.nonzero(open_land)
        near = cKDTree(woods).query(np.column_stack([columns + 0.5, rows + 0.5]) * pixel - builder.half)[0] < IN_SIGHT
        print(f"From {100 * near.mean():.0f} % of the open land it is less than {IN_SIGHT:.0f} m to a small wood.")
        if near.mean() < MOSTLY:
            problems.append(f"only {100 * near.mean():.0f} % of the open land has a small wood within {IN_SIGHT:.0f} m")
    return problems


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Checks the trees outside the forests.")
    parser.add_argument("--world", default=os.path.join(build_trees.REPO, "world_build"))
    parser.add_argument("--layout", default=os.path.join(build_trees.WORLD_DATA, "layout.json"))
    parser.add_argument("--caves", default=os.path.join(build_trees.WORLD_DATA, "caves.json"))
    parser.add_argument("--forests", default=stands.SETTINGS)
    parser.add_argument("--groves", default=groves.SETTINGS)
    parser.add_argument("--meadows", default=meadows.SETTINGS)
    args = parser.parse_args()
    try:
        problems = check(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.groves, args.meadows)
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole groves in {args.world} (run build_groves.py first): {error!r}", file=sys.stderr)
        return 2
    for problem in problems:
        print(f"PROBLEM: {problem}")
    print("The trees of the open land are fine." if not problems else f"{len(problems)} problems.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

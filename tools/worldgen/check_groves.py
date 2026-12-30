#!/usr/bin/env python3
"""Checks the trees outside the forests that build_groves.py placed (#414; docs/design/world-building.md, "The trees of the open land"), on the whole continent, and those of the bridges of living roots (#464).

    tools/worldgen/check_groves.py [--world DIR]

It reads the files as the game does, and goes over every one: none may float or be buried, stand on a road, in water, in a settlement or the mouth of a cave, in the closed wood or a felled ground of a forest, or in the trunk of another; and
the trees of the forests have to be there all as build_trees.py left them. It says how many trees and which places there are in each region, how far one is from a small wood in the open
land, and exits 1 when something is wrong. The lamp trees (#458) may stand in a closed wood, for a road goes through it there, but have
to stand beside a road of theirs, and a city or a town that such a road goes to must have some before its gates.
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
import roads  # noqa: E402
import root_bridges  # noqa: E402
import rocks  # noqa: E402
import stands  # noqa: E402

FLOATS = 0.02  # metres that a tree can stand above the ground
SUNK = 2.5  # and in it: on the steepest slope the roots of the widest go in so deep, or they would show on the lower side
OPEN = ("grassland", "plains", "heath")  # the land in which one is never far from a small wood
IN_SIGHT = 400.0  # metres
BY_ROAD = 16.0  # metres that a lamp tree is from the middle of such a road at the most
AT_GATE = 20.0  # and from the end of it before a town that it lights
MOSTLY = 0.6  # of that land has one so near


def read(folder):
    """The facts of the finished trees, and of each: the number of its kind, of its forest or region, and x, height, z and its size."""
    with open(os.path.join(folder, "trees.json"), encoding="utf-8") as f:
        facts = json.load(f)
    with open(os.path.join(folder, "trees.bin"), "rb") as f:
        table = np.frombuffer(f.read(4 * 6 * int(facts["squares"])), "<i4").reshape(-1, 6)
        numbers = np.frombuffer(f.read(), "<f4").reshape(-1, build_rocks.TREE_NUMBERS).astype(np.float64)
    return facts, np.repeat(table[:, 2], table[:, 5]), np.repeat(table[:, 3], table[:, 5]), numbers[:, [0, 1, 2, 4]]


def check(world, layout, caves, forests, what, which_meadows, bridges=root_bridges.SETTINGS):
    facts, kind, of, numbers = read(os.path.join(world, "trees"))
    before, stood, _ = build_groves.read_forests(os.path.join(world, "trees", "raw"))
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
    # Where a bridge of living roots (#464) is in a forest, its two trees are there, and what was in its way isn't.
    held = root_bridges.Bridges(root_bridges.read(bridges), builder, kinds)
    crowns, frees = (np.array([one[key] for one in kinds.values()])[stood[0]] * stood[1][:, 4] for key in ("crown", "free"))
    gone = int(held.in_the_way(stood[1][:, 0], stood[1][:, 2], crowns, frees).sum())
    grown = int((held.forests([one["id"] for one in before["forests"]]) >= 0).sum())
    if int((~mine).sum()) != before["count"] - gone + grown:
        problems.append(f"{int((~mine).sum())} trees in the forests, and not the {before['count']} of build_trees.py" + (f" without the {gone} and with the {grown} of the bridges of roots" if gone or grown else ""))
    if held.all:
        off = cKDTree(numbers[np.isin(kind, held.kind)][:, [0, 2]]).query(held.numbers[:, [0, 2]])[0] > 0.1 if np.isin(kind, held.kind).any() else np.ones(len(held.kind), bool)
        problems += [f"{id} is without a tree of its own" for id in sorted({bridge["id"] for bridge, is_off in zip(held.of, off) if is_off})]
        print(f"{len(held.all)} bridges of living roots, for which {gone} trees of the forests made way")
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
    # The trees of a bridge stand at the edge of the path and of the brook, between which it goes; the walk over it (walk_bridges.gd) shows that they leave room.
    holds = np.isin(own, held.kind)
    none(~holds & (builder.roads.beside(x, z, 8.0) < room), "stand on a road")
    none(~holds & (builder.water.beside(x, z, 8.0) < room), "stand in a river or a brook")
    none(ground < np.maximum(builder.painter.lake_level_at(x, z), builder.painter.sea_level), "stand in a lake or the sea")
    grown = {name for one in settings["by_hand"] for name in one.get("in", ())}
    for place in builder.layout.get("settlements", []):
        if place.get("underground") or place["id"] in grown:
            continue
        inside = rocks.inside_outline(x, z, place["outline"]) > 0.0 if "outline" in place else np.hypot(x - place["at"][0], z - place["at"][1]) < place["radius"]
        none(inside, f"stand in {place['id']}")
    for cave in builder.caves:
        none(np.hypot(x - cave["mouth"][0], z - cave["mouth"][1]) < build_trees.BY_CAVE, "stand at the mouth of a cave")
    lamps = np.isin(own, [names.index(name) for name in settings["lamps"].get("kinds", ())])
    none(~lamps & ~holds & ~builder.is_free(x, z), "stand in a forest that is not open there, or where people cleared it")
    away = cKDTree(numbers[:, [0, 2]]).query(np.column_stack([x, z]), k=2)[0][:, 1]
    none(away < 0.35, "stand in the trunk of another")

    if settings["lamps"]:
        ways = [(road, line) for road, line in roads.read(os.path.join(world, "ground")) if road["importance"] in settings["lamps"]["along"]]
        off = np.zeros(len(x), bool)
        off[lamps] = cKDTree(np.concatenate([line[:, :2] for _, line in ways])).query(np.column_stack([x[lamps], z[lamps]]))[0] > BY_ROAD
        none(off, "are lamp trees and stand beside no road of theirs")
        towns = {place["id"] for place in builder.layout.get("settlements", []) if place.get("kind") in settings["lamps"]["reach"]}
        # Not where a bridge ends at the gate: there is only water beside the road.
        at_gates = [(id, line[end, :2]) for road, line in ways for id, end in ((road.get("from"), 0), (road.get("to"), -1)) if id in towns
                    and not any(cross["kind"] == "bridge" and np.hypot(*(line[end, :2] - cross["at"])) < cross["span"] / 2 + AT_GATE for cross in road.get("crossings", ()))]
        is_lit = [(np.hypot(x[lamps] - end[0], z[lamps] - end[1]) < AT_GATE).any() for _, end in at_gates]
        lit, dark = ([id for (id, _), has in zip(at_gates, is_lit) if has == which] for which in (True, False))
        print(f"{int(lamps.sum())} lamp trees; {len(lit)} of the {len(at_gates)} gates with a road that has them are lit" + (f"; the dark ones are of {', '.join(sorted(set(dark)))}" if dark else ""))
        for id in sorted(set(dark) - set(lit)):
            problems.append(f"no gate of {id} has a lamp tree")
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
    parser.add_argument("--bridges", default=root_bridges.SETTINGS)
    parser.add_argument("--groves", default=groves.SETTINGS)
    parser.add_argument("--meadows", default=meadows.SETTINGS)
    args = parser.parse_args()
    try:
        problems = check(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.groves, args.meadows, args.bridges)
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole groves in {args.world} (run build_groves.py first): {error!r}", file=sys.stderr)
        return 2
    for problem in problems:
        print(f"PROBLEM: {problem}")
    print("The trees of the open land are fine." if not problems else f"{len(problems)} problems.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

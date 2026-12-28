#!/usr/bin/env python3
"""Checks the mushrooms, the crystals and the ice that build_wonders.py placed (#419; docs/design/world-building.md, "Mushrooms, crystals and ice"), on the whole continent.

    tools/worldgen/check_wonders.py [--world DIR]

It reads the files as the game does, and goes over every one: none may hang above the ground or be under it, reach over a road, into water, a settlement or the mouth of a cave, stand in a
tree, a fallen trunk or a rock, and ice lies only where there is snow. A bracket has to be at a trunk. It says how many there are in each region, and exits 1 when
something is wrong.
"""

import argparse
import os
import sys

import ground_env

PROG = "check_wonders.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

import build_trees  # noqa: E402
import build_wonders  # noqa: E402
import check_rocks  # noqa: E402
import fallen  # noqa: E402
import stands  # noqa: E402
import wonders  # noqa: E402

AT_TRUNK = 1.6  # metres from the middle of a trunk to its bark, at the most


def check(world, layout, caves, forests, what, what_fell):
    settings = wonders.read_settings(what)
    facts, kind, numbers = check_rocks.read(world, "wonders")
    builder = build_wonders.Builder(world, layout, caves, forests, settings, what_fell, forests)
    if facts["ground"] != builder.ground["input"] or facts["trees"] != build_wonders.signature(world):
        return ["they are of an earlier ground, or of other trees: run build_wonders.py"]
    names = facts["kinds"]
    on_wood = np.array([name.startswith("bracket_") for name in names])[kind]
    pieces = check_rocks.Pieces(builder, names, kind[~on_wood], numbers[~on_wood])
    pieces.check_height()
    pieces.check_place(np.zeros(len(pieces.x), bool))
    away, which = builder.taken.query(pieces.circles, k=min(build_wonders.NEXT, builder.taken.n)) if builder.taken is not None else (np.full((len(pieces.circles), 1), np.inf), np.zeros((len(pieces.circles), 1), int))
    wide = pieces.wide[:, None]
    pieces.none(pieces.any_of((away < np.where(wide < build_wonders.SMALL, builder.nearly[which], builder.wholly[which]) + wide - 0.02).any(axis=1)), "stand in a tree, a trunk or a rock")
    snowy = np.zeros(len(pieces.x))
    ice = np.flatnonzero(np.array([name.startswith("ice_") for name in names])[pieces.kind])
    for i in ice:
        x, z = (round(value / 64.0) * 64.0 for value in (pieces.x[i], pieces.z[i]))
        land = _land(builder, x, z)
        snowy[i] = land.at(land.broad["snowy"], pieces.x[i:i + 1], pieces.z[i:i + 1])[0]
    pieces.none(np.isin(np.arange(len(pieces.x)), ice) & (snowy < 0.09), "are of ice, where there is hardly any snow")
    problems = pieces.problems
    if on_wood.any():
        trees, lying = builder.wood[:2]
        starts, ends, _, _ = fallen.lines(lying[1], lying[2], {name: builder.fallen_settings["kinds"][name] for name in lying[0]})
        trunks = np.concatenate([trees[2][:, [0, 2]], *(starts + share * (ends - starts) for share in np.linspace(0.0, 1.0, 9))])
        off = cKDTree(trunks).query(numbers[on_wood][:, [0, 2]])[0]
        if (off > AT_TRUNK).any():
            problems.append(f"{int((off > AT_TRUNK).sum())} brackets are at no trunk")
    x, z = numbers[:, 0], numbers[:, 2]
    region = builder.regions.at(x, z)
    print(f"{len(x)} mushrooms, crystals and pieces of ice")
    for number, name in enumerate(settings["regions"]):
        some = region == number
        if some.any():
            print(f"  {name}: {int(some.sum())}; " + ", ".join(f"{count} {names[one]}" for one, count in enumerate(np.bincount(kind[some], minlength=len(names))) if count))
    if len(facts["landmarks"]) != len(settings["places"]):
        problems.append("not all places of wonders.json are there")
    return problems


_lands = {}


def _land(builder, x, z):
    if (x, z) not in _lands:
        pixel = builder.tiles.pixel
        _lands[x, z] = builder.land(build_wonders.grids.Grid(x - 64.0, z - 64.0, pixel, round(128.0 / pixel) + 1))
    return _lands[x, z]


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Checks the mushrooms, the crystals and the ice of the continent.")
    parser.add_argument("--world", default=os.path.join(build_trees.REPO, "world_build"))
    parser.add_argument("--layout", default=os.path.join(build_trees.WORLD_DATA, "layout.json"))
    parser.add_argument("--caves", default=os.path.join(build_trees.WORLD_DATA, "caves.json"))
    parser.add_argument("--forests", default=stands.SETTINGS)
    parser.add_argument("--fallen", default=fallen.SETTINGS)
    parser.add_argument("--wonders", default=wonders.SETTINGS)
    args = parser.parse_args()
    try:
        problems = check(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.wonders, args.fallen)
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: they are not whole in {args.world} (run build_wonders.py first): {error!r}", file=sys.stderr)
        return 2
    for problem in problems:
        print(f"PROBLEM: {problem}")
    print("The mushrooms, the crystals and the ice are fine." if not problems else f"{len(problems)} problems.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Checks the mushrooms, the crystals and the ice that build_wonders.py placed (#419; docs/design/world-building.md, "Mushrooms, crystals and ice"), on the whole continent.

    tools/worldgen/check_wonders.py [--world DIR]

It reads the files as the game does, and goes over every one: none may hang above the ground or be under it, reach over a road, into water, a settlement or the mouth of a cave, stand in a
tree, a fallen trunk or a rock, or in the black water of a glade, and ice lies only where there is snow. A bracket has to be at a trunk. It says how many there are in each region, and exits 1 when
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
import roads  # noqa: E402
import signposts  # noqa: E402
import some_tiles  # noqa: E402
import stands  # noqa: E402
import wonders  # noqa: E402

AT_TRUNK = 1.6  # metres from the middle of a trunk to its bark, at the most, but for a tree with roots like walls
BENT = 2.7  # and from the straight line along a giant that lies there (2.4 m where it bends most, and some are larger), beside how thick that is
ON_TOP = 0.5  # metres over the ground from which on a mushroom grows on a trunk that lies there


def check(world, layout, caves, forests, what, what_fell, godot):
    settings = wonders.read_settings(what)
    facts, kind, numbers = check_rocks.read(world, "wonders")
    builder = build_wonders.Builder(world, layout, caves, forests, settings, what_fell, forests, godot)
    if facts["ground"] != builder.ground["input"] or facts["trees"] != build_wonders.signature(world):
        return ["they are of an earlier ground, or of other trees: run build_wonders.py"]
    names = facts["kinds"]
    on_wood = np.array([name.startswith("bracket_") for name in names])[kind]
    top = {name for some in settings["brackets"].values() for one in some if one["top"] for name in (*one["kinds"], *one["glowing"])}
    on_wood |= np.isin(np.array(names)[kind], list(top)) & (numbers[:, 1] - check_rocks.Heights(builder.tiles).at(numbers[:, 0], numbers[:, 2]) > ON_TOP)
    pieces = check_rocks.Pieces(builder, names, kind[~on_wood], numbers[~on_wood])
    pieces.check_height()
    pieces.check_place(np.zeros(len(pieces.x), bool))
    pieces.none(pieces.any_of(~builder.is_between(*pieces.circles.T, pieces.wide, but=0.02)), "stand in a tree, a trunk or a rock")
    pieces.none(pieces.any_of(builder.in_pool(*pieces.circles.T, pieces.wide - 0.02)), "stand in black water")
    roofs = {name: size["roof"] for name, size in some_tiles.read_json(wonders.SIZES).items() if "roof" in size}
    for i in np.flatnonzero(np.isin(np.array(names)[pieces.kind], list(roofs))):
        if not builder.is_between(pieces.x[i:i + 1], pieces.z[i:i + 1], 0.8 * roofs[names[pieces.kind[i]]])[0]:
            pieces.problems.append(f"an {names[pieces.kind[i]]} has a tree or a rock under its roof, at {pieces.x[i]:.0f}, {pieces.z[i]:.0f}")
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
        starts, ends, wide, _ = fallen.lines(lying[1], lying[2], {name: builder.fallen_settings["kinds"][name] for name in lying[0]})
        trunks = np.concatenate([trees[2][:, [0, 2]], *(starts + share * (ends - starts) for share in np.linspace(0.0, 1.0, 9))])
        off = cKDTree(trunks).query(numbers[on_wood][:, [0, 2]])[0]
        lost = off > AT_TRUNK
        if builder.regions.roots is not None:
            lost &= builder.regions.roots.away(*numbers[on_wood][:, [0, 2]].T) > 0.3
        # And what lies there and is as thick as one is high, which is never quite straight.
        thick = np.flatnonzero((wide > 1.0) & (np.hypot(*(ends - starts).T) > 1.0))
        for start, end, reach in zip(starts[thick], ends[thick], wide[thick]):
            way = end - start
            at = numbers[on_wood][lost][:, [0, 2]] - start
            along = np.clip(at @ way / (way @ way), 0.0, 1.0)
            lost[np.flatnonzero(lost)[np.hypot(*(at - along[:, None] * way).T) < reach + BENT]] = False
        if lost.any():
            x, y, z = numbers[on_wood][lost][0, :3]
            problems.append(f"{int(lost.sum())} brackets are at no trunk, as at {x:.1f}, {y:.1f}, {z:.1f}")
    x, z = numbers[:, 0], numbers[:, 2]
    print(f"{len(x)} mushrooms, crystals and pieces of ice")
    for number, (name, one) in enumerate(settings["regions"].items()):
        its_own = {kind for part in one["parts"].values() for a_set in part["sets"] for piece in settings["sets"][a_set]["pieces"] for kind in piece["kinds"]}
        some = (builder.regions.at(x, z, one["over"]) == number) & np.isin(np.array(names)[kind], list(its_own))
        if some.any():
            print(f"  {name}: {int(some.sum())}; " + ", ".join(f"{count} {names[one]}" for one, count in enumerate(np.bincount(kind[some], minlength=len(names))) if count))
    of_roads = signposts.Roads(roads.read(os.path.join(world, "ground")), builder.layout)
    problems += signposts.lies(facts["signs"], of_roads)
    bare = [f"{node} at {x:.0f}, {z:.0f}" for node, (x, z) in of_roads.forks().items() if not any(np.hypot(one["at"][0] - x, one["at"][1] - z) < signposts.OF_FORK for one in facts["signs"])]
    print(f"{len(facts['signs'])} signpost trees with {sum(len(one['arms']) for one in facts['signs'])} names" + (f"; none at {', '.join(bare)}" if bare else ""))
    if len(facts["landmarks"]) != len(settings["places"]):
        there = {place["id"] for place in facts["landmarks"]}
        problems.append(f"not all places of wonders.json, guard_trees.json and resting_places.json are there, but for {', '.join(place['id'] for place in settings['places'] if place['id'] not in there)}")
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
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    try:
        problems = check(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.wonders, args.fallen, args.godot)
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: they are not whole in {args.world} (run build_wonders.py first): {error!r}", file=sys.stderr)
        return 2
    for problem in problems:
        print(f"PROBLEM: {problem}")
    print("The mushrooms, the crystals and the ice are fine." if not problems else f"{len(problems)} problems.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

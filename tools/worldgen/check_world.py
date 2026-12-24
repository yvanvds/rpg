#!/usr/bin/env python3
"""Checks the world that build_world.py built, by hand (#269;
docs/design/world-building.md, "The coarse map").

    tools/worldgen/build_world.py --layers-only
    tools/worldgen/check_world.py [--world DIR]

The built world is output: no gate and no CI run builds or measures it. Run this
after a change to data/world/layout.json, before committing it. It needs numpy,
and reads the layers and map.json in world_build/ (or --world). It checks that

- every river runs down, on the ground, without a gap, to the river it joins, a
  lake or the sea;
- every feature shows on the map, and every fixed point is on dry land;
- Mossbrook lies as its scene has it: a river 50 to 250 m to its east, which
  reaches the sea under its own name, the Elderwood on the hills to its north and
  a pass to its south.

Exit codes: 0 all well, 1 something is wrong (a line for each problem), 2 bad
usage, no built world there, or numpy is missing.
"""

import argparse
import json
import math
import os
import sys

PROG = "check_world.py"
REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
LAYERS = ("height", "land", "biome", "water", "feature")

try:
    import numpy as np
except ImportError:
    print(f"{PROG}: it needs numpy (the package python3-numpy)", file=sys.stderr)
    sys.exit(2)


class World:
    """A built world: map.json as [facts], and its layers by name."""

    def __init__(self, folder):
        with open(os.path.join(folder, "map.json"), encoding="utf-8") as f:
            self.facts = json.load(f)
        self.layers = {name: np.load(os.path.join(folder, name + ".npy")) for name in LAYERS}
        self.names = {int(number): name for number, name in self.facts["features"].items()}

    def at(self, layer, x, z):
        """The value of [layer] at world position (x, z); off the map, its edge's
        (the sea)."""
        half, pixel, grid = self.facts["size"] / 2, self.facts["pixel"], self.layers[layer]
        row, column = (min(max(int((v + half) // pixel), 0), len(grid) - 1) for v in (z, x))
        return grid[row, column]

    def highest_near(self, x, z):
        """The height of the highest of the pixels round (x, z)."""
        half = self.facts["pixel"] / 2
        return max(self.at("height", x + dx, z + dz) for dx in (-half, half) for dz in (-half, half))

    def water(self, x, z):
        return self.facts["water"][self.at("water", x, z)]


def check_rivers(world):
    rivers = {river["id"]: river for river in world.facts["rivers"]}
    for name, river in rivers.items():
        points = river["points"]
        if len(points) < 2:
            yield f"river \"{name}\": it has no course"
            continue
        steps = list(zip(points, points[1:]))
        uphill = sum(b[2] > a[2] for a, b in steps)
        gaps = sum(math.dist(a[:2], b[:2]) > world.facts["pixel"] * 1.5 for a, b in steps)
        # A lake's height is its bed. Between two pixels the ground is that of neither.
        above = sum(level > world.highest_near(x, z) + 0.01 for x, z, level, *_ in points if world.water(x, z) == "river")
        for count, what in ((uphill, "runs uphill"), (gaps, "has a gap"), (above, "runs above the ground")):
            if count:
                yield f"river \"{name}\": it {what} at {count} points"
        x, z = points[-1][:2]
        end = world.water(x, z)
        if river["joins"]:
            joined = rivers.get(river["joins"], {"points": []})
            if min((math.dist(point[:2], [x, z]) for point in joined["points"]), default=math.inf) > 1.0:
                yield f"river \"{name}\": it does not end in {river['joins']}, which it joins"
        elif end != ("sea" if river["ends_in"] == "sea" else "lake"):
            yield f"river \"{name}\": it ends in {end}, not in {river['ends_in']}"


def check_places(world):
    shown = set(np.unique(world.layers["feature"]).tolist())
    for number, name in world.names.items():
        if number not in shown:
            yield f"feature \"{name}\": it does not show on the map"
    for point in world.facts["fixed_points"]:
        x, z = point["at"]
        if not world.at("land", x, z) or world.water(x, z) != "none":
            yield f"fixed point \"{point['id']}\": it is not on dry land"


def check_mossbrook(world):
    """What docs/design/world-building.md says of the village's place."""
    home = next((p["at"] for p in world.facts["fixed_points"] if p["id"] == "mossbrook"), None)
    if home is None:
        return
    x, z = home
    river = next((r for r in world.facts["rivers"] if r["id"] == "river_moss"), None)
    if river is None:
        yield "Mossbrook: there is no river \"river_moss\""
    else:
        nearest = min(river["points"], key=lambda p: math.dist(p[:2], home))
        if not 50 <= nearest[0] - x <= 250 or abs(nearest[1] - z) >= 100:
            yield (f"Mossbrook: its river passes {nearest[0] - x:.0f} m to the east and {nearest[1] - z:.0f} m to the "
                   "south, not 50 to 250 m to the east")
        if river["joins"] or river["ends_in"] != "sea":
            yield "Mossbrook: its river does not reach the sea under its own name"
    # North is -z.
    for distance in (800, 1200, 1600, 2000):
        biome = world.facts["biomes"][world.at("biome", x, z - distance)]
        if biome != "forest":
            yield f"Mossbrook: {distance} m to the north it is {biome}, not the Elderwood"
    if world.at("height", x, z - 1600) <= world.at("height", x, z) + 20:
        yield "Mossbrook: the Elderwood is not on hills"
    if not any(world.names.get(int(world.at("feature", x, z + d))) == "south_pass" for d in range(200, 2000, 16)):
        yield "Mossbrook: no pass lies to the south"


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Checks a world build_world.py built.")
    parser.add_argument("--world", default=os.path.join(REPO, "world_build"), help="where it was built")
    args = parser.parse_args()
    try:
        world = World(args.world)
    except (OSError, ValueError, KeyError) as error:
        print(f"{PROG}: no built world in {args.world} (run build_world.py first): {error}", file=sys.stderr)
        return 2
    problems = [problem for check in (check_rivers, check_places, check_mossbrook) for problem in check(world)]
    for problem in problems:
        print(f"{PROG}: {problem}", file=sys.stderr)
    print(f"{PROG}: {'FAILED' if problems else 'PASSED'}: {len(world.facts['rivers'])} rivers, "
          f"{len(world.names)} features, {len(world.facts['fixed_points'])} fixed points, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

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
- no river crosses itself or another, or runs through a fixed point;
- a river for ships is wide and deep enough for them from where they can sail it to the sea,
  without a narrow place, and falls gently;
- the arms of a river begin in it, and carry together what it had; a delta (a river with arms
  that ends in the sea) has three or more, which all reach the sea;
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
# What a ship needs: metres of width and of depth, and at most this fall, as a tangent (some
# 0.8 m/s of current in build_water.py).
SHIPS, SHIPS_FALL = (100.0, 4.0), 0.006
ROUND_MEETING = 3.0  # how many times the width of the wider river two rivers run side by side where they meet
DELTA_ARMS = 3  # with the river itself
CARRIED = 0.04  # how far width times depth may be off where an arm leaves
FIXED_CLEAR = 40.0  # metres of dry ground between a river and a fixed point, at least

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


def crossing(a, b):
    """The first place where two lines of points cross, as (x, z), or None."""
    way, theirs = np.diff(a, axis=0), np.diff(b, axis=0)
    for i in range(len(way)):
        to = b[:-1] - a[i]
        cross = way[i, 0] * theirs[:, 1] - way[i, 1] * theirs[:, 0]
        with np.errstate(divide="ignore", invalid="ignore"):
            t = (to[:, 0] * theirs[:, 1] - to[:, 1] * theirs[:, 0]) / cross
            u = (to[:, 0] * way[i, 1] - to[:, 1] * way[i, 0]) / cross
        # Not at the end of a step: the next one of the same river begins there, and one that joins it ends there.
        if ((t > 1e-6) & (t < 1 - 1e-6) & (u > 1e-6) & (u < 1 - 1e-6)).any():
            return tuple(a[i])
    return None


def shared_water(river, other):
    """The first place where a river lies in the water of [other], but round where one joins the
    other or leaves it, as (x, z), or None."""
    a, b = np.array(river["points"]), np.array(other["points"])
    if river["joins"] == other["id"]:
        meet = a[-1]
    elif other["joins"] == river["id"]:
        meet = b[-1]
    elif river["arm_of"] == other["id"]:
        meet = a[0]
    elif other["arm_of"] == river["id"]:
        meet = b[0]
    elif river["joins"] and river["joins"] == other["joins"] and math.dist(a[-1][:2], b[-1][:2]) < b[-1][3] + a[-1][3]:
        return None  # They come together where both join a third.
    else:
        meet = None
    for x, z, _, width, *_ in a[::4]:
        away = np.hypot(b[:, 0] - x, b[:, 1] - z)
        at = int(away.argmin())
        near = away[at] < (width + b[at, 3]) / 2
        if near and (meet is None or math.dist(meet[:2], (x, z)) > ROUND_MEETING * max(width, b[at, 3])):
            return x, z
    return None


def check_crossings(world):
    rivers = {river["id"]: river for river in world.facts["rivers"] if len(river["points"]) > 1}
    lines = {name: np.array(river["points"])[:, :2] for name, river in rivers.items()}
    names = sorted(lines)
    for i, name in enumerate(names):
        for other in names[i:]:
            a, b = lines[name], lines[other]
            if (a.min(axis=0) > b.max(axis=0)).any() or (b.min(axis=0) > a.max(axis=0)).any():
                continue
            at = crossing(a, b)
            if at:
                yield f"river \"{name}\": it crosses {'itself' if other == name else other} at ({at[0]:.0f}, {at[1]:.0f})"
    for name in names:
        river = rivers[name]
        for other in names:
            at = shared_water(river, rivers[other]) if other != name else None
            if at:
                yield f"river \"{name}\": its water runs into that of {other} at ({at[0]:.0f}, {at[1]:.0f}), where they do not meet"
    for river in world.facts["rivers"]:
        for point in world.facts["fixed_points"]:
            dry = min(math.dist(p[:2], point["at"]) - p[3] / 2 for p in river["points"])
            if dry < FIXED_CLEAR:
                yield f"river \"{river['id']}\": it runs {'through' if dry < 0 else f'{dry:.0f} m from'} fixed point \"{point['id']}\""


def check_ships(world):
    rivers = world.facts["rivers"]
    for river in rivers:
        first = river["ships_from"]
        if first is None:
            continue
        where = f"river \"{river['id']}\": ships"
        points = np.array(river["points"])[first:]
        for column, need, what in ((3, SHIPS[0], "wide"), (4, SHIPS[1], "deep")):
            worst = points[np.argmin(points[:, column])]
            if worst[column] < need:
                yield f"{where} need it {need:g} m {what}, and it is {worst[column]:.1f} m at ({worst[0]:.0f}, {worst[1]:.0f})"
        steps = np.maximum(np.hypot(*np.diff(points[:, :2], axis=0).T), 1e-6)
        # Over 40 m, because the levels are rounded.
        down, along = (np.convolve(v, np.ones(min(10, len(v))), "valid") for v in (-np.diff(points[:, 2]), steps))
        fall = down / along
        if fall.max() > SHIPS_FALL:
            at = points[np.argmax(fall)]
            yield f"{where} cannot sail up where it falls {1000 * fall.max():.1f} m in a kilometre, at ({at[0]:.0f}, {at[1]:.0f})"
        if river["joins"] or river["ends_in"] != "sea":
            yield f"{where} do not get to the sea"


def check_sizes(world):
    """No river gets narrower on its way, but where an arm leaves it, and there none of its water is lost."""
    for river in world.facts["rivers"]:
        points = np.array(river["points"])
        arms = {}
        for arm in world.facts["rivers"]:
            if arm["arm_of"] == river["id"]:
                away = np.hypot(*(points[:, :2] - arm["points"][0][:2]).T)
                if away.min() > 1.0:
                    yield f"river \"{arm['id']}\": it does not begin in {river['id']}, which it is an arm of"
                else:
                    arms.setdefault(int(away.argmin()), []).append(arm)
        for i in np.flatnonzero(np.diff(points[:, 3]) < 0):
            if i + 1 not in arms:
                yield f"river \"{river['id']}\": it gets narrower at ({points[i, 0]:.0f}, {points[i, 1]:.0f})"
        for i, there in arms.items():
            had = points[max(i - 1, 0), 3] * points[max(i - 1, 0), 4]
            carried = points[i, 3] * points[i, 4] + sum(arm["points"][0][3] * arm["points"][0][4] for arm in there)
            if abs(carried / had - 1.0) > CARRIED:
                yield (f"river \"{river['id']}\": where {' and '.join(arm['id'] for arm in there)} leaves it, "
                       f"they carry {100 * carried / had:.0f}% of what it had")
        if arms and river["ends_in"] == "sea":
            reach = [arm["id"] for there in arms.values() for arm in there if arm["ends_in"] == "sea" and not arm["joins"]]
            if len(reach) + 1 < DELTA_ARMS:
                yield f"river \"{river['id']}\": its delta has {len(reach) + 1} arms that reach the sea, not {DELTA_ARMS} or more"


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
    checks = (check_rivers, check_crossings, check_ships, check_sizes, check_places, check_mossbrook)
    problems = [problem for check in checks for problem in check(world)]
    for problem in problems:
        print(f"{PROG}: {problem}", file=sys.stderr)
    print(f"{PROG}: {'FAILED' if problems else 'PASSED'}: {len(world.facts['rivers'])} rivers, "
          f"{len(world.names)} features, {len(world.facts['fixed_points'])} fixed points, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

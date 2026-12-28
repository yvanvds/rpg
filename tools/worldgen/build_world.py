#!/usr/bin/env python3
"""Builds the coarse map of the world from its layout spec, and pictures of it
(#245; docs/design/world-building.md, "The coarse map").

    tools/worldgen/build_world.py                 # layers and previews, in world_build/
    tools/worldgen/build_world.py --docs          # and docs/images/world_overview.jpg and world_features.jpg
    tools/worldgen/build_world.py --layers-only   # no pictures
    tools/worldgen/build_world.py --spec FILE --out DIR --pixel 32

It needs numpy, and Pillow for the pictures. From data/world/layout.json it
writes, by default at 16 m a pixel:

- the layers, as numpy .npy files: height, land, biome, water, water_level and
  feature. The same spec gives the same bytes, every time;
- map.json: what the numbers in the layers mean, and the rivers, lakes, fixed
  points, settlements and highest point as data;
- summary.txt, the same for people, which it also prints;
- relief.png, biomes.png, overview.png (the settlements, and the roads between them if the detailed ground is built) and features.png (every feature's name and
  id), with the brooks and the small lakes if build_ground.py has made them for
  this map.

Exit codes: 0 done, 1 the layout is wrong (one line for each problem, naming
the feature), 2 bad usage, or numpy or Pillow is missing.
"""

import argparse
import json
import os
import sys

PROG = "build_world.py"
REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DOCS_IMAGES = os.path.join(REPO, "docs", "images")

try:
    import numpy as np
except ImportError:
    print(f"{PROG}: it needs numpy (the package python3-numpy)", file=sys.stderr)
    sys.exit(2)

import courses  # noqa: E402
import layout as layouts  # noqa: E402
import terrain  # noqa: E402
from settlements import KINDS  # noqa: E402


# Metres between the points of a pass in map.json: less would show its pixels.
PASS_STEP = 64.0
# And between the places of small_lakes.npy, which are those of the detailed ground.
POND_PIXEL = 2.0


def pass_points(world, line):
    """[x, z, height] along the line of a pass, where it lies on the map."""
    places = []
    for a, b in zip(line, line[1:]):
        steps = max(round(((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2) ** 0.5 / PASS_STEP), 1)
        places += [[a[0] + (b[0] - a[0]) * i / steps, a[1] + (b[1] - a[1]) * i / steps] for i in range(steps)]
    cells = [world.bent_cell(place) for place in [*places, line[-1]]]
    return [[*world.place_of(cell), round(float(world.height.flat[cell]), 1)]
            for i, cell in enumerate(cells) if i == 0 or cell != cells[i - 1]]


def describe(world):
    """What map.json holds."""
    area = (world.pixel / 1000.0) ** 2
    names = {terrain.feature_number(f): f["id"] for f in world.layout["features"]}
    land = int(world.land.sum())
    top = int(np.argmax(np.where(world.land, world.height, -np.inf)))
    x, z = world.place_of(top)

    def end_of(river):
        return "sea" if river.end == terrain.rivers.SEA else world.lakes[river.end - 1]["id"]

    rivers = []
    for river in world.rivers:
        line = river.line
        on_land = [world.water[world.cell_of(point)] == 0 for point in line]
        cuts = (courses.sample(world, world.height, line[:, courses.X], line[:, courses.Z]) - line[:, courses.LEVEL])[on_land]
        rivers.append({
            "id": river.feature["id"],
            "name": river.feature["name"],
            "length": round(float(np.hypot(*np.diff(line[:, :2], axis=0).T).sum()), 1),
            "joins": river.joins.feature["id"] if river.joins else "",
            "ends_in": end_of(river),
            "from_lake": world.lakes[river.leaves - 1]["id"] if river.leaves else "",
            "arm_of": river.arm_of.feature["id"] if river.arm_of else "",
            "share": river.feature.get("share", 1.0),
            # The first of its points where ships can sail; from there on they can to its end.
            "ships_from": river.ships_from,
            "km2": round(float(river.drained[-1]) / 1e6, 2),
            "deepest_cut": round(max(float(cuts.max(initial=0.0)), 0.0), 1),
            "points": courses.points_of(river.line),
        })
    points = []
    for point in world.layout["fixed_points"]:
        cell = world.cell_of(point["at"])
        points.append({"id": point["id"], "name": point["name"], "at": point["at"],
                       "height": round(float(world.height[cell]), 1),
                       "biome": terrain.BIOMES[world.biome[cell]]})
    settlements = []
    for settlement in world.layout.get("settlements", []):
        cell = world.cell_of(settlement["at"])
        settlements.append({**settlement, "height": round(float(world.height[cell]), 1), "biome": terrain.BIOMES[world.biome[cell]]})
    return {
        "size": world.layout["size"], "pixel": world.pixel, "sea_level": world.sea_level, "seed": world.seed,
        "rock_above": world.layout["rock_above"], "snow_above": world.layout["snow_above"],
        "biomes": terrain.BIOMES, "water": terrain.WATER,
        "features": {str(number): name for number, name in sorted(names.items(), key=lambda item: item[1])},
        "land_km2": round(land * area, 2),
        "biome_share": {name: round(float((world.biome[world.land] == i).sum()) / max(land, 1), 4)
                        for i, name in enumerate(terrain.BIOMES) if name != "sea"},
        "highest": {"height": round(float(world.height.flat[top]), 1), "at": [x, z],
                    "feature": names.get(int(world.features.flat[top]), "")},
        "river_columns": courses.COLUMNS,
        "rivers": rivers,
        "lakes": [{"id": lake["id"], "name": lake["name"], "level": round(world.lake_levels[i], 1),
                   "km2": round(int((world.water == i).sum()) * area, 2)} for i, lake in enumerate(world.lakes, 1)],
        "ranges": [f["id"] for f in terrain.of_type(world.layout, "mountains")],
        "passes": [{"id": f["id"], "name": f["name"], "points": pass_points(world, f["line"])}
                   for f in terrain.of_type(world.layout, "pass")],
        "fixed_points": points,
        "settlements": settlements,
    }


def summary(facts, layout):
    size = facts["size"] / 1000
    lines = [f"World: {size:g} x {size:g} km at {facts['pixel']:g} m a pixel, seed {facts['seed']}",
             f"Land: {facts['land_km2']:.1f} km2, {100 * facts['land_km2'] / size ** 2:.0f}% of the map",
             "", "Biomes, as a share of the land:"]
    lines += [f"  {name:<10} {100 * share:5.1f}%" for name, share in facts["biome_share"].items()]
    top = facts["highest"]
    lines += ["", f"Highest point: {top['height']:.0f} m at ({top['at'][0]:.0f}, {top['at'][1]:.0f}), in {top['feature']}"]
    lines += ["", "Rivers:"]
    for river in facts["rivers"]:
        end = "the sea" if river["ends_in"] == "sea" else river["ends_in"]
        way = f"joins {river['joins']}, which ends in {end}" if river["joins"] else f"ends in {end}"
        first, last = river["points"][0], river["points"][-1]
        if river["arm_of"]:
            way = f"an arm of {river['arm_of']} with {100 * river['share']:.0f}% of its water, {way}"
        if river["ships_from"] is not None:
            ships = river["points"][river["ships_from"]:]
            sailed = sum(np.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(ships, ships[1:]))
            way += (f"; ships can sail its last {sailed / 1000:.1f} km, from {ships[0][2]:.1f} m above the sea, "
                    f"at least {min(p[3] for p in ships):.0f} m wide and {min(p[4] for p in ships):.1f} m deep")
        lines.append(f"  {river['id']:<18} {river['length'] / 1000:5.1f} km, {first[3]:.0f} to {last[3]:.0f} m wide, from {river['km2']:.1f} km2, "
                     f"{way}; deepest cut {river['deepest_cut']:.0f} m")
    lines += ["", "Lakes:"]
    lines += [f"  {lake['id']:<18} {lake['km2']:5.2f} km2, {lake['level']:.0f} m above the sea" for lake in facts["lakes"]]
    lines += ["", "Fixed points:"]
    lines += [f"  {p['id']:<18} at ({p['at'][0]:g}, {p['at'][1]:g}), {p['height']:.0f} m, {p['biome']}" for p in facts["fixed_points"]]
    lines += ["", "Settlements:"]
    for s in sorted(facts["settlements"], key=lambda s: (KINDS.index(s["kind"]), s["id"])):
        people = ", ".join(s["people"]) + (f" (also {', '.join(s['others'])})" if s["others"] else "")
        tribe = f"; {s['tribe']}, {'in use' if s['in_use'] else 'not in use'}" if s["kind"] == "camp" else ""
        lines.append(f"  {s['id']:<18} {s['kind']:<6} {s['name']} at ({s['at'][0]:g}, {s['at'][1]:g}), {s['height']:.0f} m, {s['biome']}: {people}{tribe}")
    lines += ["", "Features:"]
    lines += [f"  {f['id']:<18} {f['type']:<10} {f['name']}" for f in sorted(
        layout["features"], key=lambda f: (list(layouts.TYPES).index(f["type"]), f["id"]))]
    return "\n".join(lines) + "\n"


def brooks_of(world, out):
    """The lines of the brooks (#291), if the detailed ground of this same map is built in [out]; else none."""
    try:
        with open(os.path.join(out, "ground", "water.json"), encoding="utf-8") as f:
            water = json.load(f)
        points = np.load(os.path.join(out, "ground", "streams.npy")).astype(float)
        rivers = {river["id"]: [point[:len(courses.COLUMNS)] for point in river["points"]] for river in water["rivers"]}
        if rivers != {river.feature["id"]: courses.points_of(river.line) for river in world.rivers}:
            return []
        return [points[stream["first"]:stream["first"] + stream["count"]] for stream in water["streams"]]
    except (OSError, ValueError, KeyError):
        return []


def ponds_of(world, out):
    """The small lakes (#443), if the detailed ground of this same map is built in [out]; else none: the places in the water of each, x and z, and how far apart those are."""
    if not brooks_of(world, out):
        return []
    try:
        with open(os.path.join(out, "ground", "water.json"), encoding="utf-8") as f:
            lakes = json.load(f)["small_lakes"]
        inside, found = np.load(os.path.join(out, "ground", "small_lakes.npy")), []
        for lake in lakes:
            rows, columns = np.nonzero(inside[lake["first"]:lake["first"] + lake["count"] ** 2].reshape(lake["count"], lake["count"]) > 0.0)
            found.append((np.column_stack([lake["x0"] + columns * POND_PIXEL, lake["z0"] + rows * POND_PIXEL]), POND_PIXEL))
        return found
    except (OSError, ValueError, KeyError):
        return []


def roads_of(world, out):
    """The roads (#382), if the detailed ground of this same map, with these settlements, is built in [out]; else none:
    [(what it is, its points)]."""
    try:
        with open(os.path.join(out, "ground", "roads.json"), encoding="utf-8") as f:
            facts = json.load(f)
        points = np.load(os.path.join(out, "ground", "roads.npy")).astype(float)
        if facts["settlements"] != [[s["id"], *s["at"]] for s in world.layout.get("settlements", [])]:
            return []
        return [(road, points[road["first"]:road["first"] + road["count"]]) for road in facts["roads"]]
    except (OSError, ValueError, KeyError):
        return []


def write(world, layout, out):
    """Writes everything but the pictures into the directory [out]; returns the
    summary."""
    os.makedirs(out, exist_ok=True)
    for name, layer in world.layers().items():
        np.save(os.path.join(out, name + ".npy"), layer)
    facts = describe(world)
    with open(os.path.join(out, "map.json"), "w", encoding="utf-8") as f:
        json.dump(facts, f, ensure_ascii=False)
        f.write("\n")
    text = summary(facts, layout)
    with open(os.path.join(out, "summary.txt"), "w", encoding="utf-8") as f:
        f.write(text)
    return text


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Builds the coarse world map from its layout spec.")
    parser.add_argument("--spec", default=os.path.join(REPO, "data", "world", "layout.json"), help="the layout")
    parser.add_argument("--out", default=os.path.join(REPO, "world_build"), help="where the output goes")
    parser.add_argument("--pixel", type=float, default=16.0, help="metres a pixel (default 16)")
    parser.add_argument("--layers-only", action="store_true", help="make no pictures")
    parser.add_argument("--docs", action="store_true", help="also write world_overview.jpg and world_features.jpg in docs/images/")
    args = parser.parse_args()
    if args.pixel <= 0:
        parser.error("--pixel must be above 0")
    if args.docs and args.layers_only:
        parser.error("--docs needs the pictures")
    if not args.layers_only:
        try:
            import render
        except ImportError:
            print(f"{PROG}: the pictures need Pillow (the package python3-pillow); or use --layers-only", file=sys.stderr)
            return 2
    try:
        layout = layouts.load(args.spec)
        world = terrain.World(layout, args.pixel)
    except layouts.LayoutError as error:
        for problem in error.problems:
            print(f"{PROG}: {args.spec}: {problem}", file=sys.stderr)
        return 1

    text = write(world, layout, args.out)
    if not args.layers_only:
        render.write_previews(world, args.out, brooks_of(world, args.out), roads_of(world, args.out), DOCS_IMAGES if args.docs else None, ponds_of(world, args.out))
    print(text + f"\nWritten to {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Puts the towns in the built world: their houses (#493; docs/design/world-building.md, "The towns"), and what lies round them, with the streets (#497; docs/design/towns.md, "How a town is laid out").

    tools/worldgen/build_fields.py       # first: all that a house may not stand in
    tools/worldgen/build_towns.py        # then this: world_build/towns/
    tools/worldgen/build_towns.py --only x2z4     # only the towns of which something stands in that tile of the ground (repeatable); the others stay as they are
    tools/worldgen/build_regions.py      # and, when it says that it dug, or that a street changed: the ground
    tools/worldgen/build_meadows.py

data/world/towns/<settlement>.json says which house of assets/houses/ stands where, and which way it faces. This works out how high it stands on the ground that is there, and digs a little of that away where
it has to (towns.py); it moves nothing, and stops when a house would stand in a tree, a rock, a road, water, a field or another house. It writes in world_build/towns/:

- for each house of assets/houses/ that stands somewhere, <house>_afar.scn, <house>_outside.scn, <house>_inside.scn and <house>.json (finish_towns.gd);
- for each town, <town>.json: what stands where, how high, and turned how far; and <town>_dug.bin: how much lower the ground is made;
- for each that needs them, <id>_foot.scn: the stones under its walls and the steps before its doors.
- for each town that is laid out (town_plan.py): <id>_plot.scn and .json for the plot of each house, and for each that has none (data/plots/), <town>_common_<x>_<z>.scn and .json for the pieces of its common land, by their square of 44 m,
  <town>_grass.bin: how high the grass may be, every 25 cm; and <town>_kept.bin: how much of the ground is the town's, for build_regions.py.

And towns.json, which is written last: which towns there are, on which ground, and from which files the houses came. The game reads it all (scripts/world/towns.gd). Without any file of a town there is no
world_build/towns/, and the world is as it was.

It takes some 4 s for a house that is new or has changed, and 5 s for the rest; a town that is laid out takes a minute, of which its plots some 25 s when all of them are new.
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
import town_dice  # noqa: E402
import town_plan  # noqa: E402
import towns  # noqa: E402
from noise import fractal  # noqa: E402

REPO = towns.REPO
HOUSES = os.path.join(REPO, "assets", "houses")
# What decides on the parts of a house, beside the house itself.
CUTTERS = [os.path.join(REPO, "tools", "houses", "house_parts.gd"), os.path.join(REPO, "tools", "worldgen", "finish_towns.gd")]
# And on its plot.
PLOTTERS = [os.path.join(REPO, "tools", "plots"), os.path.join(REPO, "tools", "worldgen", "finish_towns.gd"), os.path.join(REPO, "scripts", "world", "plot.gd")]
GRASS = 0.25  # metres from place to place of the map of the grass of a town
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


def plot_stamp(one):
    """What decides on a plot: its description, its house, the ground, and the tools."""
    about = hashlib.md5(json.dumps(one, sort_keys=True).encode())
    files = [os.path.join(folder, name) for path in PLOTTERS for folder, name in ([(path, name) for name in sorted(os.listdir(path)) if name.endswith(".gd")] if os.path.isdir(path) else [os.path.split(path)])]
    for path in files + ([os.path.join(HOUSES, f"{one['house']}.scn")] if one["house"] else []):
        with open(path, "rb") as f:
            about.update(f.read())
    return about.hexdigest()


def plots_of(plan, placed, ground, height, lake=None):
    """What finish_towns.gd needs for each plot of a town and each piece of its common land, with where that stands: [(place, level, what)]. [lake]: how high the water is that the town stands at."""
    found = []
    by_id = {house.id: house for house in placed}
    for id, place in plan.lots:
        house = by_id.get(id)
        level = house.level if house is not None else float(farmland.at_places(ground, height, *place.at[:, None])[0])
        found.append((place, level, {"name": f"{id}_plot", "house": house.kind if house is not None else "", "plot": plan.plots[id].about}, plan.plots[id].places()))
    for name, middle, plot in plan.commons():
        level = float(farmland.at_places(ground, height, *middle[:, None])[0])
        own = np.array([at for some in plot.values() if isinstance(some, list) for part in some for at in ([part["at"]] if "at" in part else part.get("line", part.get("around", [])))], float)
        found.append((towns.Place(middle, 180.0), level, {"name": name, "house": "", "plot": plot}, own))
    planks = plan.planks()
    if planks is not None:
        if lake is None:
            raise stands.SettingsError(f"{plan.id} has decks, and there is no lake")
        name, middle, plot = planks
        own = np.array([at for one in plot["decks"] for at in one["line"]] + [one["at"] for one in plot["things"]], float)
        found.append((towns.Place(middle, 180.0), lake + town_plan.DECK, {"name": name, "house": "", "plot": plot}, own))
    if lake is not None:
        for _, level, what, _ in found:
            what["plot"] = {**what["plot"], "water": round(lake - float(level), 3)}
    return [(place, level, {**what, "ground": towns.ground_seen(place, level, own.min(axis=0) - 5.0, own.max(axis=0) + 5.0, ground, height)}) for place, level, what, own in found]


def grass_of(plan, plots, made):
    """The map of how high the grass of a town may be: (x, z, how many across, the bytes): 255 as elsewhere. [made]: of each plot what finish_towns.gd says of it."""
    boxes = []
    for place, _, what in plots:
        about = made[what["name"]]["grass"]
        wide, deep = about["wide"], len(about["high"]) // max(about["wide"], 1)
        corners = np.array(about["from"]) + np.array([[0, 0], [wide, 0], [0, deep], [wide, deep]]) * about["cell"]
        boxes.append((place, about, wide, deep, place.out(corners)))
    low = np.floor(np.min([box[-1].min(axis=0) for box in boxes], axis=0))
    side = int(np.ceil(np.max(np.max([box[-1].max(axis=0) for box in boxes], axis=0) - low) / GRASS))
    found = np.full((side, side), 255, np.uint8)
    for place, about, wide, deep, corners in boxes:
        first, last = (np.floor((some - low) / GRASS).astype(int).clip(0, side) for some in (corners.min(axis=0), corners.max(axis=0) + 1.0))
        x, z = np.meshgrid(low[0] + (np.arange(first[0], last[0]) + 0.5) * GRASS, low[1] + (np.arange(first[1], last[1]) + 0.5) * GRASS)
        seen = place.into(np.stack([x, z], axis=-1))
        column, row = (np.floor((seen[..., i] - about["from"][i]) / about["cell"]).astype(int) for i in (0, 1))
        is_in = (column >= 0) & (row >= 0) & (column < wide) & (row < deep)
        high = np.full(x.shape, 255, np.uint8)
        high[is_in] = np.frombuffer(about["high"], np.uint8).reshape(deep, wide)[row[is_in], column[is_in]]
        here = np.s_[first[1]:last[1], first[0]:last[0]]
        found[here] = np.minimum(found[here], high)
    return float(low[0]), float(low[1]), side, found


def ground_of(some, tiles, plan=None):
    """The grid of whole places of the ground round those houses of the settings, and round all of the [plan]."""
    at = np.array([one["at"] for one in some] + ([place for street in plan.streets + plan.ditches for place in street["line"][:, :2]] + [place.at for _, place in plan.lots] if plan is not None else []), float)
    low, high = at.min(axis=0) - 20.0 - MARGIN, at.max(axis=0) + 20.0 + MARGIN
    side, half = float(np.ceil(np.max(high - low) / 16.0) * 16.0), tiles.size / 2
    low = np.clip(np.floor(low / 16.0) * 16.0, -half, half - side)
    return grids.Grid(low[0], low[1], tiles.pixel, int(side / tiles.pixel) + 1)


def names_of_plots(standing, plans):
    return {name for id in standing if plans[id] is not None for name in [*(f"{one}_plot" for one in plans[id].plots), *(name for name, *_ in plans[id].commons() + ([plans[id].planks()] if plans[id].planks() else []))]}


def in_the_way(house, others, dug, ground, there, fields):
    """What a house would stand in, in words, or "": with what lies where the ground is [dug] away for it."""

    def near(points, more, what):
        """Whether one of the [points], each x, z and a radius, is nearer than so much."""
        points = np.asarray(points, float).reshape(-1, 3)
        points = points[np.hypot(*(points[:, :2] - house.place.at).T) < 40.0]
        if not len(points):
            return ""
        away = towns.away(house.outlines, points[:, 0], points[:, 1]) - points[:, 2]
        lost = np.abs(farmland.at_places(ground, dug, points[:, 0], points[:, 1])) > 0.05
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
    for points, more, what in ((along([*there.roads, *fields.tracks()]), towns.OFF["road"], "a road"), (along(there.water), towns.OFF["water"], "the water"), (along(fields.paths()), towns.OFF["path"], "a footpath"),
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


def build(world, layout, settings, houses, forests, godot, only=None, plots=town_plan.PLOTS):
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
    plans = {id: towns.plan_of(id, settings, plots) for id in standing}
    for id, ones in standing.items():
        if not ones:
            raise stands.SettingsError(f"{id}.json has no houses: a town without them needs no file")
        for one in ones:
            if not towns.is_of(one, there.places[id], plans[id]):
                raise stands.SettingsError(f"{one['id']} stands outside the land of {id}")
        if some is None or id not in before["towns"] or some.reach(ground_of(ones, tiles, plans[id])):
            again.append(id)

    os.makedirs(out, exist_ok=True)
    stamps = {kind: stamp_of(kind, houses) for kind in sorted({one["house"] for ones in standing.values() for one in ones})}
    were = before["houses"] if before is not None else {}
    new = [kind for kind, stamp in stamps.items() if were.get(kind) != stamp or not os.path.exists(os.path.join(out, f"{kind}.json"))]
    if new:
        finish(godot, "cut", out, *new)
        say(f"cut {', '.join(new)}")

    laid = {}
    # Only a town that has something over the water looks for a lake.
    lakes = {id: towns.lake_of(world, plans[id]) for id in again}
    for id in again:
        ground = ground_of(standing[id], tiles, plans[id])
        height = np.nan_to_num(tiles.read(ground), nan=-1000.0)
        placed = []
        for one in standing[id]:
            with open(os.path.join(out, f"{one['house']}.json"), encoding="utf-8") as f:
                house = towns.House(one, json.load(f), ground, height, lakes[id])
            if house.dug.min() < -towns.MOST_DUG:
                raise stands.SettingsError(f"{house.id}: the ground falls {house.falls:.1f} m under it, and {-house.dug.min():.1f} m would have to be dug away: move it, or turn it")
            stops = in_the_way(house, placed, house.dug, ground, there, fields)
            if stops:
                raise stands.SettingsError(f"{house.id} can't stand there: it would be in {stops}")
            say(f"{house.id} stands in {id}, {house.level:.2f} m high; the {'bed' if house.is_over else 'ground'} falls {house.falls:.2f} m under it" + (f", and {-house.dug.min():.2f} m of it is dug away" if house.dug.min() < 0 else "") + (f", and it is raised by {house.dug.max():.2f} m" if house.dug.max() > 0 else ""))
            placed.append(house)
        if plans[id] is not None:
            low, high = np.array([ground.x0, ground.z0]), np.array([ground.x0, ground.z0]) + (ground.count - 1) * ground.pixel
            trees, rocks = there.standing(lambda x, z: (x > low[0]) & (z > low[1]) & (x < high[0]) & (z < high[1]))
            wrong = plans[id].in_the_way({house.id: house.outlines for house in placed}, trees, rocks, there.roads, there.water, fields.sown)
            if wrong:
                raise stands.SettingsError(f"{id} does not fit there:\n  " + "\n  ".join(wrong))
            say(f"{id}: nothing of its {len(plans[id].streets)} streets and {len(plans[id].plots)} plots is in the way of another, or in a field or the water")
            with open(os.path.join(settings, f"{id}.json"), encoding="utf-8") as f:
                without = len(town_dice.missing_in(json.load(f)))
            if without:
                say(f"{id}: {without} of what stands on its common land have no dice yet: when they are done, write those with town_dice.py --number --only {id}")
        dug = np.sum([house.dug for house in placed], axis=0)
        if plans[id] is not None:
            # Where a house was dug in the ground stays as it is for that.
            dug = np.where(dug == 0.0, plans[id].dug(*ground.places()), dug)
        laid[id] = placed, ground, height, dug.astype("<f4")

    # All can stand where they should: only now what was there goes. Until this is whole, there is nothing.
    if os.path.exists(os.path.join(out, "towns.json")):
        os.remove(os.path.join(out, "towns.json"))
    of_plots, stamps_of_plots = {}, dict((before or {}).get("plots", {}))
    feet, dug_now = [], {id for id in (before or {}).get("dug", []) if id in standing and id not in again}
    abouts = {}
    changed = any(id not in standing for id in (before or {}).get("dug", []))
    for id, (placed, ground, height, dug) in laid.items():
        path = os.path.join(out, f"{id}_dug.bin")
        were_dug = np.fromfile(path, "<f4") if os.path.exists(path) else np.zeros(1, "<f4")
        # A map of another size is another place too.
        changed |= bool(dug.any() or were_dug.any()) and not np.array_equal(dug.ravel(), were_dug)
        if dug.any():
            dug_now.add(id)
        dug.tofile(path)
        if plans[id] is not None:
            path = os.path.join(out, f"{id}_kept.bin")
            kept = plans[id].kept(*ground.places(), 0.5 + 0.5 * fractal(*ground.places(), 1, "town", 23.0, 2))
            if lakes[id] is not None:
                # The bed of the lake is nobody's: sand and mud, as it was.
                kept *= np.clip((height - lakes[id]) / 0.3, 0.0, 1.0).astype("<f4")
            changed |= not os.path.exists(path) or not np.array_equal(np.fromfile(path, "<f4"), kept.ravel())
            kept.tofile(path)
        of_plots[id] = plots_of(plans[id], placed, ground, height + dug, lakes[id]) if plans[id] is not None else []
        feet += [{"name": house.id, "house": house.kind, "seed": i + 1, "ground": house.ground_round(ground, height + dug)} for i, house in enumerate(placed) if not house.is_over]
        about = {"id": id, "ground": {"x": ground.x0, "z": ground.z0, "cell": ground.pixel, "count": ground.count}, "houses": [
            {"id": house.id, "house": house.kind, "at": [float(house.place.at[0]), round(float(house.level), 3), float(house.place.at[1])], "turn": round(float(house.place.turn), 5)} for house in placed]}
        if plans[id] is not None:
            about["streets"] = [{"id": one["id"], "surface": one["surface"], "line": np.round(one["line"], 2).tolist()} for one in plans[id].streets]
            about["places"] = plans[id].about.get("places", [])
            about["greens"] = [one["around"] for one in plans[id].greens]  # with the bridges, how one goes on where no street does
            about["bridges"] = [[one["from"], one["to"]] for one in plans[id].about.get("bridges", [])]
        was = some_tiles.read_json(os.path.join(out, f"{id}.json"))
        # The streets are painted on the ground.
        changed |= (was or {}).get("streets") != about.get("streets")
        abouts[id] = about
    known = {one["id"] for ones in standing.values() for one in ones if "over" not in one}
    for name in os.listdir(out):
        if name.endswith("_foot.scn") and (name[:-9] not in known or name[:-9] in {foot["name"] for foot in feet}):
            os.remove(os.path.join(out, name))
    listed = os.path.join(out, "feet.json")
    with open(listed, "w", encoding="utf-8") as f:
        json.dump(feet, f)
    if feet:
        finish(godot, "foot", out, listed)
    os.remove(listed)
    # The plots, each when something of it changed.
    wanted, made = [what for some in of_plots.values() for _, _, what in some], {}
    for what in wanted:
        stamp = plot_stamp(what)
        if stamps_of_plots.get(what["name"]) != stamp or not all(os.path.exists(os.path.join(out, what["name"] + end)) for end in (".scn", ".json")):
            made[what["name"]] = what
        stamps_of_plots[what["name"]] = stamp
    if made:
        with open(listed, "w", encoding="utf-8") as f:
            json.dump(list(made.values()), f)
        finish(godot, "plots", out, listed)
        os.remove(listed)
        say(f"built {len(made)} plots and pieces of common land")
    for id, some in of_plots.items():
        facts = {}
        for _, _, what in some:
            facts[what["name"]] = some_tiles.read_json(os.path.join(out, what["name"] + ".json"))
            facts[what["name"]]["grass"]["high"] = bytes.fromhex(facts[what["name"]]["grass"]["high"])
        if some:
            x, z, side, high = grass_of(plans[id], some, facts)
            high.tofile(os.path.join(out, f"{id}_grass.bin"))
            abouts[id]["grass"] = {"x": x, "z": z, "cell": GRASS, "count": side}
            abouts[id]["plots"] = [{"name": what["name"], "id": what["name"].removesuffix("_plot") if what["name"].endswith("_plot") else "", "house": what["name"][:-5] if what["house"] else "", "at": [float(place.at[0]), round(float(level), 3), float(place.at[1])], "turn": round(float(place.turn), 5),
                                    "reaches": facts[what["name"]]["reaches"], "stands": facts[what["name"]]["stands"], **({"decks": facts[what["name"]]["decks"]} if "decks" in facts[what["name"]] else {}),
                                    **({"far": what["plot"]["far"]} if "far" in what["plot"] else {})} for place, level, what in some]
        with open(os.path.join(out, f"{id}.json"), "w", encoding="utf-8") as f:
            json.dump(abouts[id], f, indent=1)
            f.write("\n")
    # What is left of what stands nowhere any more.
    stamps_of_plots = {name: stamp for name, stamp in stamps_of_plots.items() if name in names_of_plots(standing, plans)}
    kept = {f"{id}{end}" for id in standing for end in (".json", "_dug.bin", *(["_grass.bin", "_kept.bin"] if plans[id] is not None else []))} | {f"{name}{end}" for name in stamps_of_plots for end in (".scn", ".json")}
    kept |= {f"{kind}{end}" for kind in stamps for end in (".json", "_afar.scn", "_outside.scn", "_inside.scn")}
    for name in os.listdir(out):
        if name not in kept and not name.endswith("_foot.scn"):
            os.remove(os.path.join(out, name))
    with open(os.path.join(out, "towns.json.part"), "w", encoding="utf-8") as f:
        json.dump({"ground": there.ground["input"], "towns": list(standing), "dug": sorted(dug_now), "houses": stamps, "plots": stamps_of_plots}, f, indent=1)
        f.write("\n")
    os.replace(os.path.join(out, "towns.json.part"), os.path.join(out, "towns.json"))
    say(f"written to {out}" + (". What is dug, or a street, changed: build the regions and the meadows again" if changed else ". The ground is as it was, so nothing else has to be built again"))
    return 0


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Puts the houses of the towns in the built world.")
    parser.add_argument("--world", default=os.path.join(REPO, "world_build"), help="where the ground is built; it writes in its towns/")
    parser.add_argument("--layout", default=os.path.join(build_trees.WORLD_DATA, "layout.json"), help="the layout, with its settlements")
    parser.add_argument("--towns", default=towns.SETTINGS, help="the folder with the file of each town")
    parser.add_argument("--houses", default=HOUSES, help="the folder with the houses that tools/generate_houses.gd built")
    parser.add_argument("--plots", default=town_plan.PLOTS, help="the folder with what lies round each house")
    parser.add_argument("--forests", default=stands.SETTINGS, help="how much room each kind of tree needs")
    parser.add_argument("--godot", default="godot", help="the Godot that cuts the houses")
    some_tiles.add_to(parser)
    args = parser.parse_args()
    try:
        return build(os.path.abspath(args.world), args.layout, args.towns, args.houses, args.forests, args.godot, args.only, args.plots)
    except (stands.SettingsError, NotFinished) as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 2
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole world in {args.world} (run build_ground.py and what comes after it first): {error!r}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

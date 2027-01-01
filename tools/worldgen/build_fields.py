#!/usr/bin/env python3
"""Lays out the fields round the towns, with what is between them and the footpaths (#496; docs/design/world-building.md, "The farmland").

    tools/worldgen/build_groves.py       # first: the trees, and the rocks and the wonders that keep clear of them
    tools/worldgen/build_fields.py       # then this: world_build/fields/
    tools/worldgen/build_fields.py --only x2z4    # only the towns whose fields or footpaths are in that tile of the ground (repeatable); those of the others stay
    tools/worldgen/build_regions.py      # and then what goes by it: the ground, with its ditches and its ploughed land
    tools/worldgen/build_meadows.py      # and what flowers there, with the hedges

data/world/farmland.json says which towns have fields, and what each lives from. They fit between all that is there: the town itself, when data/world/towns/ says how that is laid out, the roads, the water, the slopes, the trees and the rocks, none of which
moves. So run it again after any of those. For each town it writes in world_build/fields/:

- <town>.json: its fields, what grows on each, what is between them, the footpaths, and what stands there; the game reads it (scripts/world/farmland.gd);
- <town>_crops.bin and <town>_ground.bin: for the crops, which field each metre is in and how much room it has, and how high the ground is;
- <town>_dug.bin and <town>.npz: how much higher or lower the ground is made, and the rest that the tools need (farmland.Built);
- <town>.jpg: the map of its fields, to look at.

And for all of them together afar.bin, the colour that the crops give the land from afar (#503), and fields.json, which is written last: which towns there are, and on which ground.

The same input gives the same. It needs what build_ground.py needs, and takes some seconds for a town.
"""

import argparse
import json
import os
import sys
import time

import ground_env

PROG = "build_fields.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402
from scipy import ndimage  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

from noise import smoothstep  # noqa: E402

import build_trees  # noqa: E402
import build_wonders  # noqa: E402
import farmland  # noqa: E402
import grids  # noqa: E402
import groves  # noqa: E402
import meadows  # noqa: E402
import ribbons  # noqa: E402
import roads  # noqa: E402
import some_tiles  # noqa: E402
import stands  # noqa: E402
import streams  # noqa: E402
import tiles as tile_files  # noqa: E402
import town_plan  # noqa: E402
import towns as town_files  # noqa: E402
import wonders  # noqa: E402

REPO = build_trees.REPO
CROWDED, WITHIN = 5, 11.0  # so many trees within so many metres of a place are a wood
INTO_TOWN = 25.0  # metres outside the circle of a town at which a road that ends there is one that goes to it
MARGIN = 60.0  # metres round the fields and the footpaths in which the land is looked at
COLOURS = {"wheat": (226, 186, 88), "barley": (214, 204, 122), "flax": (120, 140, 214), "beans": (72, 116, 58), "cabbages": (120, 168, 140), "clover": (206, 130, 158), "hay": (164, 178, 74),
           "mown": (196, 196, 120), "pasture": (120, 160, 82), "fallow": (150, 120, 84)}
PICTURE = 2600  # how many pixels the map of a large farm is wide, about
AFAR_CELL, AFAR_SIDE = 2.0, 2048  # metres from place to place of the colours from afar, and how many there are along them at most: then they are farther apart
SOWN = 1.5  # metres of room over which what is sown takes the land over, in that
HIGHEST = 2.0  # metres that the highest crop can be, in that
LINES = {"hedge": (24, 70, 26), "bank": (120, 100, 50), "ditch": (60, 90, 200), "fence": (130, 80, 40), "baulk": (170, 190, 120)}


class World:
    """The built world, as far as the fields need it."""

    def __init__(self, folder, layout, forests, towns=town_files.SETTINGS, plots=town_plan.PLOTS):
        self.folder, self.towns, self.plots = folder, towns, plots
        self.tiles, self.ground = tile_files.Tiles.built(os.path.join(folder, "ground"))
        with open(layout, encoding="utf-8") as f:
            self.places = {place["id"]: place for place in json.load(f).get("settlements", []) if "at" in place and not place.get("underground")}
        self.water, self.roads = lines_of(folder)
        with open(forests, encoding="utf-8") as f:
            self.free = {name: kind["free"] for name, kind in json.load(f)["kinds"].items()}
        with open(groves.SETTINGS, encoding="utf-8") as f:
            self.groves = json.load(f)["seed"]

    def around(self, id, settings, footpaths=(), fields=()):
        """The farmland.Around of the town [id], with the [footpaths] that others laid before it, and clear of the [fields] that they have, as farmland.Farm.number with its grid."""
        town, at = settings["towns"][id], np.array(self.places[id]["at"], float)
        reach = np.ceil((town["reach"] * 1.12 + settings["fields"]["long"][1] / 2) / 8.0) * 8.0
        first = np.floor((at - reach) / 8.0) * 8.0
        if town["outline"]:
            # Open land is where its outline says, and not round the town (#503).
            low, high = np.min(town["outline"], axis=0) - 2 * farmland.OUTLINE[0], np.max(town["outline"], axis=0) + 2 * farmland.OUTLINE[0]
            reach = np.ceil(np.max(high - low) / 16.0) * 8.0
            first = np.floor((low + (high - low) / 2 - reach) / 8.0) * 8.0
        grid = grids.Grid(first[0], first[1], farmland.PIXEL, int(2 * reach / farmland.PIXEL) + 1)
        taken = None
        for number, of in fields:
            if abs(of.x0 - grid.x0) < of.count + grid.count and abs(of.z0 - grid.z0) < of.count + grid.count:
                x, z = grid.places()
                inside = (x >= of.x0) & (z >= of.z0) & (x <= of.x0 + of.count - 1) & (z <= of.z0 + of.count - 1)
                if inside.any():
                    away = ndimage.distance_transform_edt(number == farmland.ROUGH) * of.pixel
                    taken = np.zeros(grid.shape, bool) if taken is None else taken
                    taken[inside] |= farmland.at_places(of, away, x[inside], z[inside]) < farmland.OF_OTHERS
        # The paths can go on to other towns: to the edge of their land.
        towns = {}
        for other, place in self.places.items():
            way = at - place["at"]
            towns[other] = np.array(place["at"]) + way / max(np.hypot(*way), 1e-9) * place.get("radius", 100.0) * 0.96
        places = [first, first + 2 * reach] + [np.array(towns[one] if isinstance(one, str) else one, float) for path in (*town["paths"], *town["tracks"]) for one in path["through"] if one != "town"]
        low, high = np.min(places, axis=0) - MARGIN, np.max(places, axis=0) + MARGIN
        half = self.tiles.size / 2
        side = float(np.max(high - low))
        low = np.clip(np.floor(low / 16.0) * 16.0, -half, half - np.ceil(side / 16.0) * 16.0)
        ground = grids.Grid(low[0], low[1], self.tiles.pixel, int(np.ceil(side / 16.0) * 16.0 / self.tiles.pixel) + 1)
        height = np.nan_to_num(self.tiles.read(ground), nan=-1000.0)

        def near(x, z):
            return (x > low[0] - 20) & (z > low[1] - 20) & (x < low[0] + side + 20) & (z < low[1] + side + 20)

        trees, rocks = self.standing(near)
        # A road ends where the land of the town begins, and goes on to its houses.
        roads, plan = list(self.roads), town_files.plan_of(id, self.towns, self.plots)
        if plan is not None:
            roads += [street["line"] for street in plan.streets]
        for line in self.roads if plan is None else []:
            for end in (line[0], line[-1]):
                if np.hypot(*(end[:2] - at)) < self.places[id].get("radius", 100.0) + INTO_TOWN:
                    roads.append(np.array([end, [*(end[:2] + (at - end[:2]) * 0.6), end[2]]]))
        return farmland.Around(at, grid, ground, height, self.water, roads, trees, rocks, wood_of(grid, trees), groves.way_of_fields(self.groves, *at), towns, plan, town_files.lake_of(self.folder, plan), footpaths, taken)

    def standing(self, near):
        """What stands and lies at the places of which [near] says so: the trees, with the room that they need, and the rocks and the like, each as x, z and its radius."""
        trees, rocks = [np.zeros((0, 3))], [np.zeros((0, 3))]
        found = build_wonders.read_wood(self.folder, self.ground["input"], near)
        if found is not None:
            (names, kind, numbers, _), (_, _, lying, _), _ = found
            trees.append(np.column_stack([numbers[:, [0, 2]], np.array([self.free.get(name, 1.0) for name in names])[kind] * numbers[:, 4]]))
            rocks.append(np.column_stack([lying[:, [0, 2]], np.full(len(lying), 1.5)]))
        for what, about in (("rocks", None), ("wonders", wonders.read_settings())):
            for circles, wide in build_wonders.circles_of_rocks(self.folder, what, about, near):
                here = near(*circles.T)
                rocks.append(np.column_stack([circles, wide])[here])
        return np.concatenate(trees), np.concatenate(rocks)


def lines_of(folder):
    """The water and the roads of a built world, as lists of lines: x, z and width."""
    with open(os.path.join(folder, "ground", "water.json"), encoding="utf-8") as f:
        water = json.load(f)
    x, z, bank = (water["river_columns"].index(name) for name in ("x", "z", "bank"))
    wet = [np.array(river["points"], np.float64)[:, [x, z, bank]] * (1, 1, 2) for river in water["rivers"]]
    wet += [line[:, [streams.X, streams.Z, streams.WIDTH]] for _, _, line in ribbons.read(os.path.join(folder, "ground"), water)]
    return wet, [line[:, [roads.X, roads.Z, roads.WIDTH]] for _, line in roads.read(os.path.join(folder, "ground"))]


def wood_of(grid, trees):
    """Where on [grid] so many of the [trees] stand together that it is a wood."""
    coarse = grids.Grid(grid.x0, grid.z0, 4.0, int((grid.count - 1) * grid.pixel // 4) + 2)
    x, z = coarse.places()
    if not len(trees):
        return np.zeros(grid.shape, bool)
    many = cKDTree(trees[:, :2]).query_ball_point(np.column_stack([x.ravel(), z.ravel()]), WITHIN, return_length=True).reshape(coarse.shape)
    x, z = grid.places()
    return farmland.at_places(coarse, many.astype(float), x, z) >= CROWDED


def write(out, farm, bushes):
    """Writes what the [farm] is in the folder [out]."""
    grid, ground = farm.grid, farm.around.ground
    height = farm.around.height + farm.dug

    def level(x, z):
        return round(float(farmland.at_places(ground, height, x, z)), 3)

    def banks(one):
        """How high the ground is at both ends of a bridge, which can be where there is no map of the fields any more."""
        if one["kind"] != "bridge":
            return {}
        way = np.array([np.cos(one["turn"]), np.sin(one["turn"])]) * one["long"] / 2
        return {"banks": [level(*(np.array(one["at"]) + side * way)) for side in (-1, 1)]}

    def of(some):
        return {"x": some.x0, "z": some.z0, "cell": some.pixel, "count": some.count}

    if farm.count > 255:
        raise stands.SettingsError(f"farmland.json: {farm.id} has {farm.count} fields, and no more than 255 have a number; make them larger")
    crops = [name for name, about in farm.settings["grows"].items() if about.get("rows")]
    tall = farm.town["tall"]
    fields = [{"grows": farm.grows[i], "at": [round(v, 1) for v in farm.middle[i]], "size": round(float(farm.size[i])), "way": round(farm.ways[i], 4), **({"tall": tall[farm.grows[i]]} if farm.grows[i] in tall else {})} for i in range(1, farm.count + 1)]
    names = list(bushes)
    with open(os.path.join(out, f"{farm.id}.json"), "w", encoding="utf-8") as f:
        json.dump({
            "id": farm.id, "at": [float(v) for v in farm.around.at], "map": of(grid), "ground": of(ground), "parts": farm.parts, "fields": fields,
            "edges": [{"kind": edge["kind"], "beside": edge["beside"], "fields": edge["fields"], "line": np.round(edge["line"][::3], 1).tolist()} for edge in farm.edges],
            "paths": {path["id"]: np.round(np.column_stack([path["line"], np.full(len(path["line"]), farm.settings["paths"]["width"])]), 2).tolist() for path in farm.paths if path["id"] is not None},
            **({"tracks": {track["id"]: np.round(track["line"], 2).tolist() for track in farm.tracks}} if farm.tracks else {}),
            "things": [{**one, "at": [round(one["at"][0], 3), level(*one["at"]), round(one["at"][1], 3)], **banks(one)} for one in farm.things],
            "bushes": [[round(row[0], 2), round(row[1], 2), names[int(row[2])], round(row[3], 3), round(row[4], 3), round(row[5], 3)] for row in farm.hedges(bushes)],
        }, f, separators=(",", ":"), default=float)
        f.write("\n")
    # Of the crops only: a place in another field has no room for them.
    is_crop = np.array([False, *(name in crops for name in farm.grows[1:])])[farm.number]
    room = np.where(is_crop, np.clip(farm.room, 0.0, 25.5), 0.0)
    with open(os.path.join(out, f"{farm.id}_crops.bin"), "wb") as f:
        f.write(np.stack([np.where(is_crop, farm.number, 0), np.rint(room * 10.0)], axis=-1).astype(np.uint8).tobytes())
    x, z = grid.axes()
    every = grids.Grid(grid.x0, grid.z0, farmland.DUG, int((grid.count - 1) // farmland.DUG) + 1)
    first = round((every.x0 - ground.x0) / ground.pixel), round((every.z0 - ground.z0) / ground.pixel)
    with open(os.path.join(out, f"{farm.id}_ground.bin"), "wb") as f:
        f.write(height[first[1]:first[1] + every.count, first[0]:first[0] + every.count].astype("<f4").tobytes())
    np.savez_compressed(os.path.join(out, f"{farm.id}.npz"), number=farm.number.astype(np.uint8), part=farm.part, lies=farm.lies.astype(np.uint8))
    farm.dug.astype("<f4").tofile(os.path.join(out, f"{farm.id}_dug.bin"))


def afar(out, towns, settings):
    """Writes what the crops of all the [towns] make of the land from afar (#503), where the game's ground takes their place. Of each place the light that comes from them, as 'afar' in
    farmland.json has their colour, times how much of it they take up, and that share; and after those for all places how high they stand, in HIGHEST / 255 metres, and how far the wind bends
    them, both times that share too. So they can be mixed. Returns where that map lies."""
    farms = []
    for id in towns:
        about = some_tiles.read_json(os.path.join(out, f"{id}.json"))
        side = int(about["map"]["count"])
        farms.append((about, np.fromfile(os.path.join(out, f"{id}_crops.bin"), np.uint8).reshape(side, side, 2)))
    if not farms:
        return None
    low = np.min([[about["map"]["x"], about["map"]["z"]] for about, _ in farms], axis=0)
    high = np.max([[about["map"]["x"] + side.shape[0], about["map"]["z"] + side.shape[0]] for about, side in farms], axis=0)
    cell = max(AFAR_CELL, float(np.max(high - low)) / AFAR_SIDE)
    side = int(np.ceil(np.max(high - low) / cell))
    found, much = np.zeros((side, side, 6), np.float32), np.zeros((side, side), np.float32)
    for about, crops in farms:
        # Of each field its light, how high it stands, how far it bends, and the room that it leaves at its edge.
        looks = np.zeros((len(about["fields"]) + 1, 6))
        for i, field in enumerate(about["fields"], 1):
            looks[i] = look_afar(settings["grows"][field["grows"]], i, field.get("tall", 1.0))
        number, room = crops[..., 0], crops[..., 1] / 10.0
        share = smoothstep((room - looks[number, 5]) / SOWN + 0.5) * (looks[number, 3] > 0.0)
        rows, columns = ((np.arange(len(crops)) * about["map"]["cell"] + about["map"][axis] - start) // cell for axis, start in (("z", low[1]), ("x", low[0])))
        at = (rows[:, None] * side + columns[None, :]).astype(int).ravel()
        for i, values in enumerate((*(looks[:, :3].T), np.ones(len(looks)), looks[:, 3], looks[:, 4])):
            found[..., i] += np.bincount(at, (values[number] * share).ravel(), side * side).reshape(side, side)
        # The land of two towns can overlap, and what is sown there cannot: so it is the metres that count, once.
        much = np.maximum(much, np.bincount(at, minlength=side * side).reshape(side, side))
    found = np.rint(np.clip(found / np.maximum(much, 1.0)[..., None], 0.0, 1.0) * 255.0).astype(np.uint8)
    with open(os.path.join(out, "afar.bin"), "wb") as f:
        f.write(found[..., :4].tobytes())
        f.write(found[..., 4:].tobytes())
    return {"x": float(low[0]), "z": float(low[1]), "cell": cell, "count": side, "highest": HIGHEST}


def look_afar(grows, number, tall):
    """What afar() keeps of the field with this [number] in its town, in which that [grows], so many times as [tall] as elsewhere. Each field has its own shade, as crops.glsl gives it."""
    if not grows.get("rows"):
        return np.zeros(6)
    one, other = (np.array(colour) ** 2.2 for colour in grows.get("colours", [[1.0, 1.0, 1.0]] * 2))
    own = 0.3 * ((number * 0.618 % 1.0) * 7.31 % 1.0 - 0.5)
    shade = (one + (other - one) * (0.5 + own)) / ((one + other) / 2.0)
    return np.array([*(light_of(grows["afar"]) * shade), grows["high"] * tall / HIGHEST, grows.get("gives", 1.0), grows.get("edge", SOWN)])


def light_of(colour):
    """A colour as screens have it, as light."""
    colour = np.asarray(colour, float)
    return np.where(colour <= 0.04045, colour / 12.92, ((colour + 0.055) / 1.055) ** 2.4)


def picture(path, farm, bushes):
    """The map of the fields, three pixels to the metre, or one where there are many metres."""
    scale, grid, around = 3 if farm.grid.count * 3 <= PICTURE * 1.5 else max(round(PICTURE / farm.grid.count), 1), farm.grid, farm.around
    x, z = grid.places()
    height = farmland.at_places(around.ground, around.height + farm.dug, x, z)
    light = np.clip(1.0 + 2.2 * (np.gradient(height, axis=0) + np.gradient(height, axis=1)), 0.5, 1.5)
    colours = np.array([(178, 190, 140), *(COLOURS[name] for name in farm.grows[1:])], float)
    shown = colours[farm.number]
    ploughed = np.array([False, *(farm.settings["grows"][name]["ground"] in ("ploughed", "fallow") for name in farm.grows[1:])])[farm.number]
    shown = np.where((ploughed & (farm.room < 1.0))[..., None], (150, 170, 100), shown)
    image = Image.fromarray(np.clip(shown * light[..., None], 0, 255).astype(np.uint8)).resize((grid.count * scale,) * 2, Image.BILINEAR)
    draw = ImageDraw.Draw(image)

    def at(line):
        return [tuple(((px - grid.x0) * scale, (pz - grid.z0) * scale)) for px, pz in np.asarray(line)[:, :2]]

    def dots(points, wide, colour):
        for (px, pz) in at(points) if len(points) else ():
            draw.ellipse([px - wide, pz - wide, px + wide, pz + wide], fill=colour)

    for line in around.water:
        draw.line(at(line), fill=(60, 110, 220), width=max(8 * scale // 3, 2))
    for line in farm.roads:
        draw.line(at(line), fill=(236, 200, 90), width=4 * scale)
    dots(around.trees, 4 * scale / 3, (20, 92, 34))
    dots(around.rocks, scale, (110, 110, 110))
    for edge in farm.edges:
        if edge["kind"] == farmland.NOTHING:
            continue
        for line in farm.pieces(edge):
            draw.line(at(line), fill=LINES[edge["kind"]], width={"hedge": 6, "baulk": 2}.get(edge["kind"], 4))
    rows = farm.hedges(bushes)
    trees = [i for i, name in enumerate(bushes) if name.split("_")[0] in ("oak", "beech", "cherry", "hazel", "willow", "apple")]
    dots(rows[np.isin(rows[:, 2], trees)], 7 * scale / 3, (10, 60, 14))
    for one in farm.paths:
        draw.line(at(one["line"]), fill=(255, 250, 225), width=max(4 * scale // 3, 2))
    for one in farm.things:
        if one["kind"] != "hurdle":
            (px, pz), = at([one["at"]])
            colour = {"gate": (200, 60, 40), "stile": (240, 90, 220), "plank": (90, 240, 240), "bridge": (90, 240, 240)}.get(one["kind"], (250, 250, 90))
            draw.rectangle([px - 6, pz - 6, px + 6, pz + 6], fill=colour, outline=(20, 20, 20))
            if one["kind"] in farmland.THINGS:
                draw.text((px + 9, pz - 6), one["kind"], fill=(20, 20, 20))
    for i in range(1, farm.count + 1):
        (px, pz), = at([farm.middle[i]])
        draw.text((px - 14, pz - 5), farm.grows[i], fill=(20, 20, 20))
    image.save(path, quality=88)


def build(world, layout, forests, what, only=None, towns=town_files.SETTINGS, plots=town_plan.PLOTS):
    start = time.perf_counter()

    def say(text):
        print(f"{time.perf_counter() - start:6.0f} s  {text}", flush=True)

    some, before = some_tiles.of(only, world, "fields/fields.json", "fields", PROG)
    settings = farmland.read_settings(what)
    there = World(world, layout, forests, towns, plots)
    unknown = [id for id in settings["towns"] if id not in there.places]
    if unknown:
        raise stands.SettingsError(f"farmland.json has fields for {', '.join(unknown)}, which is no settlement of the layout above the ground")
    bushes = bushes_of(settings)
    out = os.path.join(world, "fields")
    os.makedirs(out, exist_ok=True)
    built = []
    for id in settings["towns"]:
        # The footpaths of the towns before it can come through its fields (#500).
        others = [line for other in built for line in some_tiles.read_json(os.path.join(out, f"{other}.json"))["paths"].values()]
        around = there.around(id, settings, others, [fields_of(out, other) for other in built])
        if some is not None and id in before["towns"] and not some.reach(around.ground):
            built.append(id)
            continue
        farm = farmland.Farm(id, settings, around)
        write(out, farm, bushes)
        picture(os.path.join(out, f"{id}.jpg"), farm, bushes)
        sizes = {name: sum(farm.size[i] for i in range(1, farm.count + 1) if farm.grows[i] == name) for name in settings["towns"][id]["grows"]}
        say(f"{id}: {farm.count} fields of {farm.size[1:].sum() / 1e4:.1f} hectares: " + ", ".join(f"{100 * size / max(farm.size.sum(), 1):.0f} % {name}" for name, size in sizes.items()))
        kinds = sorted({edge["kind"] for edge in farm.edges})
        say("  between them " + ", ".join(f"{sum(farmland._length(edge['line']) for edge in farm.edges if edge['kind'] == kind):.0f} m of {kind}" for kind in kinds))
        counts = sorted({one["kind"] for one in farm.things})
        say("  with " + ", ".join(f"{sum(one['kind'] == kind for one in farm.things)} {kind}" for kind in counts))
        built.append(id)
    colours = afar(out, built, settings)
    # What a town that has no fields any more left behind.
    for name in os.listdir(out):
        if name not in ("fields.json", "afar.bin") and not any(name in (f"{id}.json", f"{id}.npz", f"{id}.jpg", f"{id}_crops.bin", f"{id}_ground.bin", f"{id}_dug.bin") for id in built):
            os.remove(os.path.join(out, name))
    with open(os.path.join(out, "fields.json.part"), "w", encoding="utf-8") as f:
        json.dump({"ground": there.ground["input"], "towns": built, "afar": colours}, f, indent=1)
        f.write("\n")
    os.replace(os.path.join(out, "fields.json.part"), os.path.join(out, "fields.json"))
    say(f"written to {out}")
    return 0


def fields_of(out, id):
    """Which field each place of the town [id] is in, and the grid of that, as they were written."""
    about = some_tiles.read_json(os.path.join(out, f"{id}.json"))["map"]
    with np.load(os.path.join(out, f"{id}.npz")) as arrays:
        return arrays["number"], grids.Grid(about["x"], about["z"], about["cell"], about["count"])


def bushes_of(settings):
    """The kinds of bushes and trees that build_meadows.py can plant in a hedge, and how large each is."""
    return {**meadows.read_settings()["bushes"], **settings["trees"]}


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Lays out the fields round the towns.")
    parser.add_argument("--world", default=os.path.join(REPO, "world_build"), help="where the ground is built; it writes in its fields/")
    parser.add_argument("--layout", default=os.path.join(build_trees.WORLD_DATA, "layout.json"), help="the layout, with its settlements")
    parser.add_argument("--forests", default=stands.SETTINGS, help="how much room each kind of tree needs")
    parser.add_argument("--fields", default=farmland.SETTINGS, help="which towns have fields, and of what")
    parser.add_argument("--towns", default=town_files.SETTINGS, help="the folder with the file of each town: its fields leave the land of a town that is laid out there to that")
    parser.add_argument("--plots", default=town_plan.PLOTS, help="the folder with what lies round each house")
    some_tiles.add_to(parser)
    args = parser.parse_args()
    try:
        return build(os.path.abspath(args.world), args.layout, args.forests, args.fields, args.only, args.towns, args.plots)
    except stands.SettingsError as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 2
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole ground in {args.world} (run build_ground.py first): {error!r}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

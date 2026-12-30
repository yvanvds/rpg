"""The parts of the open land (#416; docs/design/world-building.md, "The meadows"): which flowers and bushes the land outside the forests has, and where.

data/world/meadows.json says it. The land is shared out over regions, such as the Goldmead, each up to where the next is nearer, and along the sea lies a strip that is a
region of its own. Each region has parts, pieces of some hundreds of metres with a character of their own: they are laid out as those of a forest are
(forest_parts.lay_out), by what the land is like there and by their share of the region. A few have a place chosen by hand, such as Poppy Ring.

What grows in the forests and in the desert, which have parts of their own, is not up to this. build_meadows.py runs it.
"""

import colorsys
import json
import os

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

import borders
import causes
import forest_parts
import grids
import ground_views
import render
import roads
import rocks
from noise import fractal
from stands import SettingsError

SETTINGS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "world", "meadows.json")
WIDE = forest_parts.WIDE  # metres from place to place where the land is looked at, and the parts are laid out
CELL = 4.0  # and of the map, on which the places chosen by hand are finer
RAGGED = (190.0, 900.0, 3)  # metres by which noise moves the borders between regions, how long that is, and its octaves
INTO_EDGES = 260.0  # metres that a part goes on in the edge of a forest beside it
SHORE_RAGGED = (45.0, 300.0, 3)  # and that of the strip along the sea
MOST = 160  # numbers that the parts can have, with that of none: as Meadows.MAX_PARTS
MOST_FLOWERS = 8  # kinds in one part: as MeadowField.IN_ONE_PART

REGION = {"area": {}, "over": False, "seed": None, "everywhere": {}, "small": {}, "parts": None, "fields": False}
PART = {"share": 0.0, "likes": {}, "at": [], "ring": 0.0, "grass": 1.0, "flowers": {}, "small": {}, "bushes": {}, "hedges": 0.0}
BUSH = {"free": None, "size": None, "steep": 34.0, "high": 0.1}
IN_PART = {"each": None, "groups": [30, 0.4, 0.1], "larger": 1.0}


def read_settings(path=SETTINGS):
    """The settings, with every key filled in. What they say of the flowers, MeadowField looks at."""
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    missing = {"seed", "flowers", "grounds", "bushes", "hedge", "regions"} - set(settings)
    if missing:
        raise SettingsError(f"meadows.json needs {', '.join(sorted(missing))}")

    def filled(what, found, keys):
        missing, unknown = {key for key, value in keys.items() if value is None} - set(found), set(found) - set(keys)
        if missing or unknown:
            raise SettingsError(f"meadows.json: {what} needs {', '.join(sorted(missing)) or 'nothing more'}, and can't have {', '.join(sorted(unknown)) or 'nothing it has'}")
        return {**keys, **found}

    settings["bushes"] = {name: filled(f"the bush {name}", bush, BUSH) for name, bush in settings["bushes"].items()}
    known = {*causes.NAMES, *forest_parts.OF_LAND}
    for name, region in settings["regions"].items():
        region = settings["regions"][name] = filled(f"the region {name}", region, REGION)
        for id, part in region["parts"].items():
            what = f"the part {id} of {name}"
            part = region["parts"][id] = filled(what, part, PART)
            if set(part["likes"]) - known:
                raise SettingsError(f"meadows.json: {what} goes by an unknown {', '.join(sorted(set(part['likes']) - known))}")
            if not part["share"] and not part["at"] and not region["fields"]:
                raise SettingsError(f"meadows.json: {what} needs a share, or a place that it is at")
            unknown = {*part["bushes"]} - set(settings["bushes"]) | {*part["flowers"], *region["everywhere"]} - set(settings["flowers"])
            if unknown:
                raise SettingsError(f"meadows.json: {what} has an unknown {', '.join(sorted(unknown))}")
            if len({**region["everywhere"], **part["flowers"]}) > MOST_FLOWERS:
                raise SettingsError(f"meadows.json: {what} has more than {MOST_FLOWERS} kinds of flowers")
            part["bushes"] = {bush: filled(f"{bush} in {what}", about, IN_PART) for bush, about in part["bushes"].items()}
        if not region["area"] and not region["fields"]:
            raise SettingsError(f"meadows.json: the region {name} needs area, and can't have nothing it has")
        if not any(part["share"] for part in region["parts"].values()) and not region["fields"]:
            raise SettingsError(f"meadows.json: no part of {name} has a share")
    # Those that lie in the fields round the towns (farmland.py) come last, for they have no area of their own.
    settings["regions"] = dict(sorted(settings["regions"].items(), key=lambda one: one[1]["fields"]))
    unknown = set(settings["hedge"].get("kinds", {})) - set(settings["bushes"])
    if unknown:
        raise SettingsError(f"meadows.json: the hedges have an unknown {', '.join(sorted(unknown))}")
    if sum(len(region["parts"]) for region in settings["regions"].values()) >= MOST:
        raise SettingsError(f"meadows.json has more parts than the {MOST - 1} that there can be")
    return settings


class Meadows:
    """The parts: [names], of each number from 1 on its (region, part), and the [numbers] on a [grid]."""

    def __init__(self, names, grid, numbers):
        self.names, self.grid, self.numbers = names, grid, numbers

    def at(self, x, z):
        rows, columns = (np.clip(np.rint((v - start) / self.grid.pixel).astype(int), 0, self.grid.count - 1) for v, start in ((z, self.grid.z0), (x, self.grid.x0)))
        return self.numbers[rows, columns]


class Regions(rocks.Regions):
    """Which region each place is in: the one whose area is nearest, but in one that lies "over" the others that one."""

    def at(self, x, z):
        depth, over = np.full(np.shape(x), -np.inf), np.full(np.shape(x), -1)
        found = np.zeros(np.shape(x), int)

        def inside_of(region):
            ragged = SHORE_RAGGED if region["over"] else RAGGED
            return self._depth(region["area"], x, z) + ragged[0] * fractal(x, z, region["seed"], "meadows_edge", *ragged[1:])

        for number, (region, inside) in enumerate(zip(self.regions.values(), grids.at_once(inside_of, self.regions.values()))):
            if region["over"]:
                over = np.where((inside > 0.0) & (over < 0), number, over)
            else:
                nearer = inside > depth
                depth, found = np.where(nearer, inside, depth), np.where(nearer, number, found)
        return np.where(over >= 0, over, found)

    def _depth(self, area, x, z):
        if isinstance(area, dict) and "coast" in area:
            south = area.get("south", [-1e9, 1e9])
            return np.where((z >= south[0]) & (z < south[1]), super()._depth(area, x, z), -1e9)
        if isinstance(area, dict) and "at" in area:
            return area["within"] - np.hypot(x - area["at"][0], z - area["at"][1])
        feature = self.features.get(area.get("feature")) if isinstance(area, dict) else None
        if feature is not None and "radius" in feature:
            return feature["radius"] + area.get("within", 0.0) - np.hypot(x - feature["center"][0], z - feature["center"][1])
        return super()._depth(area, x, z)


def lay_out(settings, painter, tiles, folder, layout, parts, off_coast, seen=None):
    """The Meadows of the world in [folder], whose forests and desert have those [parts], and how the land is: (region -> part -> its share, what the land is like).
    [seen] is what forest_parts.land_seen() says of it, if somebody asked that already. Trees have parts of their own in the same regions (groves.py), by another \"parts_seed\"."""
    grid = grids.Grid(-tiles.size / 2, -tiles.size / 2, WIDE, round(tiles.size / WIDE))
    there, height = seen or forest_parts.land_seen(painter, tiles, folder, grid)
    x, z = grid.places()
    # Of the small ones only the water itself: behind the low rim of a pond the land can lie lower than that.
    lake = np.maximum(painter._coarse_at(painter.lake_level, x, z, 0), painter.small_lakes.level_at(x, z, 0.0))
    in_lake = (lake > -1e5) & (height < lake)
    if in_lake.any():
        there["by_water"] = np.maximum(there["by_water"], causes.between(ndimage.distance_transform_edt(~in_lake) * WIDE, forest_parts.BY_WATER))
    land = (height > painter.sea_level) & ~in_lake & ~of_others(parts, grid)
    of_fields = [(name, part) for name, about in settings["regions"].items() if about.get("fields") for part in about["parts"]]
    settings = {**settings, "regions": {name: about for name, about in settings["regions"].items() if not about.get("fields")}}
    region = Regions(settings, layout, off_coast).at(x, z)
    numbers, names, shares = np.zeros(grid.shape, np.uint8), [], {}
    fine = grids.Grid(grid.x0, grid.z0, CELL, grid.count * round(WIDE / CELL))

    def parts_of(region_of_settings):
        """Where in the grid the land of one of the regions is, which part lies where there, and the share of each; None if there is none of it."""
        number, about = region_of_settings
        mine = land & (region == number)
        if not mine.any():
            return None
        rows, columns = (np.flatnonzero(mine.any(axis=axis))[[0, -1]] for axis in (1, 0))
        across = max(rows[1] - rows[0], columns[1] - columns[0]) + 1
        row, column = (min(some[0], grid.count - across) for some in (rows, columns))
        here = np.s_[row:row + across, column:column + across]
        piece = grids.Grid(grid.x0 + column * WIDE, grid.z0 + row * WIDE, WIDE, int(across))
        shared = {part: {**one, "at": []} for part, one in about["parts"].items()}
        lies = forest_parts.lay_out(shared, about.get("parts_seed", about["seed"]), piece, lambda cause: there[cause][here], mine[here], mine[here])
        return here, lies, np.bincount(lies[mine[here]], minlength=len(shared) + 1)[1:] / mine.sum()

    by_hand = []
    for (name, about), laid in zip(settings["regions"].items(), grids.at_once(parts_of, enumerate(settings["regions"].values()))):
        first = len(names)
        names += [(name, part) for part in about["parts"]]
        by_hand += [(first + i, part) for i, part in enumerate(about["parts"].values(), 1) if part["at"]]
        if laid is not None:
            here, lies, share = laid
            shares[name] = dict(zip(about["parts"], share))
            numbers[here] = np.where(lies > 0, lies + first, numbers[here])
    names += of_fields
    # A place of the coarse grid is the middle of what is up to half of it away.
    index = np.minimum((np.arange(fine.count) + 1) // round(WIDE / CELL), grid.count - 1)
    numbers = numbers[np.ix_(index, index)]
    fx, fz = fine.axes()
    for number, part in by_hand:
        for px, pz, reach in part["at"]:
            columns, rows = (np.flatnonzero(np.abs(axis - at) < 1.6 * reach) for axis, at in ((fx, px), (fz, pz)))
            if not len(columns) or not len(rows):
                continue
            here = np.s_[rows[0]:rows[-1] + 1, columns[0]:columns[-1] + 1]
            ax, az = np.meshgrid(fx[columns], fz[rows])
            away = np.hypot(ax - px, az - pz)
            if not part["ring"]:
                away = away / np.maximum(1.0 + 0.45 * fractal(ax, az, 416, "meadows_by_hand", 0.9 * reach, 3), 0.4)
            numbers[here] = np.where((away < reach) & (away >= part["ring"]) & (numbers[here] > 0), number, numbers[here])
    return Meadows(names, fine, _into_the_edges(numbers, fine, painter, parts, index, land | of_others(parts, grid) & (height > painter.sea_level) & ~in_lake)), shares, grids.Layer(grid, height)


def _into_the_edges(numbers, grid, painter, parts, index, land):
    """[numbers] on [grid], with the parts that lie beside a forest going on in its edge, where that thins out (#440): the map of the coarse grid says where there is [land], by that [index]."""
    if painter.edges is None or not (numbers > 0).any():
        return numbers
    x, z = grid.places()
    more = (numbers == 0) & land[np.ix_(index, index)]
    more[more] = painter.edges.gone_at(x[more], z[more]) > borders.GONE
    away, nearest = ndimage.distance_transform_edt(numbers == 0, return_indices=True)
    return np.where(more & (away * grid.pixel < INTO_EDGES), numbers[tuple(nearest)], numbers)


def of_others(parts, grid):
    """Where on [grid] a part of a forest or of the desert lies."""
    x, z = grid.places()
    found = np.zeros(grid.shape, bool)
    for forest, (of, _) in parts.maps.items() if parts is not None else ():
        inside = (x >= of.x0) & (z >= of.z0) & (x <= of.x0 + (of.count - 1) * of.pixel) & (z <= of.z0 + (of.count - 1) * of.pixel)
        found[inside] |= parts.at(forest, x[inside], z[inside]) > 0
    return found


def picture(path, meadows, shares, height, painter, folder, layout):
    """The map of the parts, a pixel for each 8 m, with their names beside it."""
    step = round(WIDE / meadows.grid.pixel)
    here = meadows.numbers[::step, ::step]
    grid = grids.Grid(meadows.grid.x0, meadows.grid.z0, WIDE, here.shape[0])
    regions = list(dict.fromkeys(region for region, _ in meadows.names))
    colours = [(238, 232, 214)]
    for region, part in meadows.names:
        # Of one region they are of one colour, lighter and darker.
        mine = [other for of, other in meadows.names if of == region]
        hue = (regions.index(region) * 0.618) % 1.0
        much = mine.index(part) / max(len(mine) - 1, 1)
        colours.append(tuple(int(255 * v) for v in _hsv(hue + 0.05 * (much - 0.5), 0.62 - 0.35 * much, 0.5 + 0.45 * much)))
    colours = np.array(colours, np.float64)
    shown = np.clip(colours[here] * ground_views._light(height.at(grid, 1), WIDE), 0, 255)
    shown[height.at(grid, 1) < painter.sea_level] = (120, 160, 185)
    image = Image.fromarray(shown.astype(np.uint8), "RGB")
    draw = ImageDraw.Draw(image)

    def at(line):
        return [((x - grid.x0) / WIDE, (z - grid.z0) / WIDE) for x, z in line]

    for line in painter.rivers:
        draw.line(at(line[:, :2]), fill=render.WATER_COLOUR, width=2)
    for _, line in roads.read(os.path.join(folder, "ground")):
        draw.line(at(line[:, [roads.X, roads.Z]]), fill=(250, 214, 60), width=1)
    for place in layout.get("settlements", []):
        if not place.get("underground") and "at" in place:
            (x, z), = at([place["at"]])
            draw.ellipse([x - 3, z - 3, x + 3, z + 3], fill=(255, 255, 255), outline=render.INK)
            draw.text((x + 6, z - 7), place["id"], font=render._font(15), fill=(255, 255, 255), stroke_width=2, stroke_fill=render.INK)
    legend = []
    for number, (region, part) in enumerate(meadows.names, 1):
        if not legend or legend[-1][0] != region:
            legend.append((region, None, None))
        share = shares.get(region, {}).get(part, 0.0)
        legend.append((region, f"{part.replace('_', ' ')}, {100 * share:.0f} %" if share >= 0.005 else part.replace("_", " "), colours[number]))
    line, wide = 22, 260
    high = max(image.height, line * -(-len(legend) // 2) + 20)
    sheet = Image.new("RGB", (image.width + 2 * wide, high), render.PAPER)
    sheet.paste(image, (0, 0))
    draw = ImageDraw.Draw(sheet)
    for i, (region, text, colour) in enumerate(legend):
        x, y = image.width + 10 + (i // -(-len(legend) // 2)) * wide, 10 + (i % -(-len(legend) // 2)) * line
        if text is None:
            draw.text((x, y), region.replace("_", " ").capitalize(), font=render._font(17), fill=render.INK)
        else:
            draw.rectangle([x + 6, y + 2, x + 26, y + 16], fill=tuple(int(v) for v in colour), outline=render.INK)
            draw.text((x + 34, y), text, font=render._font(14), fill=render.INK)
    sheet.save(path, quality=88)


def _hsv(hue, much, light):
    return colorsys.hsv_to_rgb(hue % 1.0, much, light)

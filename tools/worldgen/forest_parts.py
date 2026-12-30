"""The parts of a forest (#424; docs/design/world-building.md, "The parts of a forest"): pieces of some hundreds of metres, each with a
character of its own, which data/world/forests.json gives it. It needs scipy.

Where they lie is decided by what the land is like there (causes.py), looked at from afar: each part likes some causes more than others,
has a noise of its own, and the strongest lies there. How strong each is besides is worked out, so that it gets the share of the
forest that the settings ask for. Those that lie at a place chosen by hand come first. What is too small to be a place goes to what lies round it.

build_trees.py makes them, by the ground of build_ground.py, and writes them in world_build/parts/, for all that goes by them: which trees grow
where (stands.py), what is painted there (paint.py, when build_regions.py runs), and the game, which gets them with the trees:

- <forest>.npy: which part lies at each place, CELL metres apart: a number from 1 on, for all forests together, and 0 where there is none;
- <forest>.jpg: the map of them, with the glades (glades.py), to look at;
- parts.json: of each number the forest and the part, and what it does to the ground; and where the maps lie. It is written last.
"""

import json
import os
import shutil

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

import borders
import causes
import glades
import grids
import ground_views
import render
import roads
import settlements
import tiles
from noise import fractal, smoothstep

ROUND = 160.0  # metres round the wood of the coarse map in which trees can stand: borders are ragged
OUTSIDE = 700.0  # metres past the outline of a forest up to which the wood there is still its own
SQUARE = 512.0  # metres: the land of a forest is squares of these
CELL = 4.0  # metres from place to place of the maps
WIDE = 8.0  # and where the land is looked at
AFAR = 42.0  # metres over which it is
LEVEL = (13.0, 4.0)  # degrees: from where on, on average, land is a little level, and where it is wholly so
BY_WATER, BY_ROAD = (85.0, 20.0), (90.0, 45.0)  # metres from a river or a brook, and from a road, at which that begins to count and does so wholly
BY_SEA = (620.0, 260.0)  # metres from the sea, as the coarse map has it
# What the land can be like, beside the causes of the ground.
OF_LAND = ("level", "by_water", "by_road", "by_sea")
NOISE = (480.0, 2, 4.4)  # metres long, octaves and how strong: the noise of each part
RAGGED = (46.0, 3, 0.9)  # and what makes their borders ragged
BY_HAND = 0.45  # how much that moves the border of one that is placed by hand, against how far it reaches
SLOPE_OVER = 14.0  # metres over which it is looked how steep the land is, for a glade
SMALLEST = 2.4e4  # square metres: a piece that is smaller goes to its neighbours
MOST = 96  # numbers there can be, with that of no part: as many as PlantField.MAX_PARTS
GROUND = {"favours", *causes.EFFECTS, *causes.LINES}  # what a part can do to the ground: the same as a cause
SOFT = 7.0  # metres over which it begins to
LEGEND = 760  # pixels that the names of the parts below the map need
GLADE_COLOUR = (244, 250, 150)
COLOURS = ((122, 74, 48), (74, 128, 58), (78, 96, 200), (206, 170, 70), (222, 224, 206), (52, 150, 150), (150, 44, 96), (24, 62, 34), (230, 130, 60), (140, 140, 140))


class Woods:
    """Which land belongs to which forest: that of the world in [folder], of [size] metres, whose [layout] says how the forests lie."""

    def __init__(self, folder, layout, size):
        with open(os.path.join(folder, "map.json"), encoding="utf-8") as f:
            facts = json.load(f)
        self.outlines = {feature["id"]: feature["outline"] for feature in layout["features"] if feature["type"] == "forest"}
        self.size, self.pixel = size, facts["pixel"]
        self.wood = np.load(os.path.join(folder, "biome.npy")) == facts["biomes"].index("forest")
        self.near, self.whose = self._shared_out()
        self.areas = {}

    def _shared_out(self):
        """Where on the coarse map trees can stand, and the number of the outline that each place belongs to, or -1: hills can lie in a
        forest, so the map itself does not say whose it is."""
        middles = (np.arange(len(self.wood)) + 0.5) * self.pixel - self.size / 2
        x, z = np.meshgrid(middles, middles)
        whose = np.full(self.wood.shape, -1)
        for number, outline in enumerate(self.outlines.values()):
            whose[self.wood & settlements.inside((x, z), outline)] = number
        if (whose < 0).all():
            return np.zeros(self.wood.shape, bool), whose
        away, nearest = ndimage.distance_transform_edt(whose < 0, return_indices=True)
        whose = np.where(away * self.pixel <= OUTSIDE, whose[tuple(nearest)], -1)
        return ndimage.distance_transform_edt(~self.wood) * self.pixel <= ROUND, whose

    def add(self, areas):
        """Small woods in open land, that the layout does not have (#410): name -> outline. They keep clear of the forests, for which nothing changes."""
        middles = (np.arange(len(self.wood)) + 0.5) * self.pixel - self.size / 2
        x, z = np.meshgrid(middles, middles)
        clear = ~self.near if (self.near | self.wood).any() else np.ones(self.wood.shape, bool)
        clear = ndimage.binary_erosion(clear, iterations=int(np.ceil(4 * SOFT / self.pixel)), border_value=1)
        for name, outline in areas.items():
            self.areas[name] = clear & settlements.inside((x, z), outline)

    def round_about(self, mine, metres):
        """The land up to so many [metres] from [mine], and that, but not what belongs to another forest."""
        others = np.logical_or.reduce([self.near, *self.areas.values()]) & ~mine
        return (ndimage.distance_transform_edt(~mine) * self.pixel <= metres) & ~others

    def land_of(self, name, pixel, around=0.0):
        """(the coarse map's pixels where trees of that forest can stand, the grid of [pixel] metres round them and round what lies up to [around] metres farther), or None if there are none."""
        mine = self.areas[name] if name in self.areas else self.near & (self.whose == list(self.outlines).index(name))
        if not mine.any():
            return None
        everything = self.round_about(mine, around) if around else mine
        rows, columns = (np.flatnonzero(everything.any(axis=axis))[[0, -1]] for axis in (1, 0))
        half = self.size / 2
        first = [np.floor((cells[0] * self.pixel - half) / SQUARE) * SQUARE for cells in (columns, rows)]
        across = max((cells[1] + 1) * self.pixel - half - start for cells, start in zip((columns, rows), first))
        return mine, grids.Grid(float(first[0]), float(first[1]), pixel, int(np.ceil(across / SQUARE)) * round(SQUARE / pixel) + 1)

    def on(self, layer, grid):
        """[layer], of the coarse map, at the places of [grid]."""
        rows, columns = (np.clip(((v + self.size / 2) // self.pixel).astype(int), 0, len(layer) - 1) for v in grid.axes()[::-1])
        return layer[np.ix_(rows, columns)]


class Parts:
    """The parts of all forests: [names], of each number from 1 on its (forest, part), and forest -> (the grid, the numbers on it). [apart] are the
    forests that lie in open land, where the coarse map has no wood."""

    def __init__(self, names, maps, grounds, apart=(), sharp=(), seed=None):
        self.names, self.maps, self.grounds, self.apart, self.sharp, self.seed = names, maps, grounds, list(apart), list(sharp), seed
        self._soft, self._reach, self.draw = None, {}, {}

    def with_numbers(self, numbers):
        """The same, with other [numbers] in the maps of some forests: forest -> those on its grid."""
        maps = {forest: (grid, numbers.get(forest, own)) for forest, (grid, own) in self.maps.items()}
        found = Parts(self.names, maps, self.grounds, self.apart, self.sharp, self.seed)
        found.draw = self.draw
        return found

    def write(self, folder, opened, forests):
        """Writes the maps of those [forests] in the world in [folder] once more, as they are now, and draws them with the glades [opened], if build() did."""
        for forest in forests:
            grid, numbers = self.maps[forest]
            tiles.save(os.path.join(folder, "parts", f"{forest}.npy"), numbers)
            if forest in self.draw:
                self.draw[forest](numbers, opened)

    def with_borders(self, seed):
        """The same, whose borders are wide and ragged, by borders.py, but for those of the parts that are [sharp]."""
        return Parts(self.names, self.maps, self.grounds, self.apart, self.sharp, seed)

    def number(self, forest, part):
        return self.names.index((forest, part)) + 1

    def at(self, forest, x, z):
        """The numbers at places of that forest."""
        grid, numbers = self.maps[forest]
        rows, columns = (np.clip(np.rint((v - start) / grid.pixel).astype(int), 0, grid.count - 1) for v, start in ((z, grid.z0), (x, grid.x0)))
        return numbers[rows, columns]

    def cause(self, number):
        """What the part of that number is called among the causes of the ground."""
        return f"part_{number}"

    def in_the_open(self):
        """The causes of the parts that count outside the wood of the coarse map too."""
        return {self.cause(number) for number, (forest, _) in enumerate(self.names, 1) if forest in self.apart}

    def as_causes(self):
        """What each part does to the ground, as the settings of a cause in ground_causes.json."""
        return {self.cause(number): ground for number, ground in enumerate(self.grounds, 1)}

    def nearest(self, forest, grid):
        """The numbers of the parts of a [forest] at the places of [grid], and where there is none that of the nearest."""
        x, z = grid.places()
        numbers = self.at(forest, x, z)
        if not (numbers > 0).any():
            return numbers
        return numbers[tuple(ndimage.distance_transform_edt(numbers == 0, return_distances=False, return_indices=True))]

    def on(self, grid):
        """How much of each of as_causes() there is at the places of [grid], 0 to 1; only of those that are there."""
        more, asides = 4 * SOFT + (1.2 * borders.REACH if self.seed is not None else 0.0), {}
        if self._soft is None:
            self._soft = []
            for forest, (map_grid, numbers) in self.maps.items():
                if self.seed is not None:
                    self._reach[forest] = borders.reach_of(numbers, self.sharp, map_grid, self.seed)
                for number in np.unique(numbers[numbers > 0]):
                    here = numbers == number
                    rows, columns = (np.flatnonzero(here.any(axis=axis))[[0, -1]] for axis in (1, 0))
                    soft = ndimage.gaussian_filter(here.astype(np.float32), SOFT / map_grid.pixel)
                    self._soft.append((self.cause(number), grids.Layer(map_grid, soft), map_grid.axes()[0][columns], map_grid.axes()[1][rows], forest))
        found = {}
        x, z = (axis[[0, -1]] for axis in grid.axes())
        for name, layer, columns, rows, forest in self._soft:
            if x[1] >= columns[0] - more and x[0] <= columns[1] + more and z[1] >= rows[0] - more and z[0] <= rows[1] + more:
                if self.seed is None:
                    much = layer.at(grid, 1)
                else:
                    if forest not in asides:
                        places = grid.places()
                        reach = borders.value_at(layer.grid, self._reach[forest], *places)
                        asides[forest] = borders.ground_aside(*places, np.where(reach > borders.NARROW + 0.5, reach, 0.35 * reach), self.seed)
                    much = borders.value_at(layer.grid, layer.values, *asides[forest]).astype(np.float32)
                if much.max() > 0.0:
                    found[name] = np.maximum(found.get(name, 0.0), much)
        return found


def land_seen(painter, ground, folder, grid):
    """(What the land is like at each place of [grid], looked at from afar: name -> 0 to 1, the causes and OF_LAND; its height)."""
    height = np.nan_to_num(ground.read(grid.grown(painter.margin)))
    there = painter.causes.at(grid, height)
    more = round(painter.margin / grid.pixel)
    height = height[more:-more, more:-more]
    slope = np.degrees(np.arctan(np.hypot(*np.gradient(ndimage.gaussian_filter(height, 1.0), grid.pixel))))
    there["level"] = causes.between(ndimage.gaussian_filter(slope, AFAR / grid.pixel), LEVEL)
    there = {name: values if name == "level" else ndimage.gaussian_filter(np.asarray(values, np.float32), AFAR / grid.pixel) for name, values in there.items()}
    there["by_water"] = causes.between(_away(painter.rivers + painter.brooks, grid), BY_WATER)
    there["by_road"] = causes.between(_away([line[:, [roads.X, roads.Z]] for _, line in roads.read(os.path.join(folder, "ground"))], grid), BY_ROAD)
    there["by_sea"] = by_sea(painter, grid)
    return there, height


def by_sea(painter, grid):
    """How near each place of [grid] is to the sea, 0 to 1."""
    if not painter.sea.any():
        return np.zeros(grid.shape)
    return causes.between(painter._coarse_at(ndimage.distance_transform_edt(~painter.sea) * painter.pixel, *grid.places()), BY_SEA)


def _away(lines, grid):
    """Metres from each place of [grid] to the nearest of the points of [lines]."""
    there = np.ones(grid.shape, bool)
    for line in lines:
        columns, rows = (np.rint((line[:, i] - start) / grid.pixel).astype(int) for i, start in enumerate((grid.x0, grid.z0)))
        inside = (rows >= 0) & (columns >= 0) & (rows < grid.count) & (columns < grid.count)
        there[rows[inside], columns[inside]] = False
    return np.full(grid.shape, 1e6) if there.all() else ndimage.distance_transform_edt(there) * grid.pixel


def lay_out(parts, seed, grid, there, land, wood):
    """Which of [parts] (part -> its settings) lies at each place of [grid]: its place in them from 1 on, and 0 outside [land]. [there](name) is
    what the land is like at those places, and [wood] says which of them count for the shares."""
    x, z = grid.places()
    rough = fractal(x, z, seed, "parts_ragged", *RAGGED[:2])
    lies = np.zeros(grid.shape, np.uint8)
    for number, part in enumerate(parts.values(), 1):
        for place in part["at"]:
            # Without the islands that its ragged border leaves round it, but with itself, however small it is.
            pieces, _ = ndimage.label(np.hypot(x - place[0], z - place[1]) < place[2] * np.maximum(1.0 + BY_HAND * rough, 0.3))
            row, column = (int(np.clip(round((v - start) / grid.pixel), 0, grid.count - 1)) for v, start in ((place[1], grid.z0), (place[0], grid.x0)))
            if pieces[row, column]:
                lies[pieces == pieces[row, column]] = number
    by_hand = lies > 0
    shared = [(number, name, part) for number, (name, part) in enumerate(parts.items(), 1) if part["share"]]
    if shared:
        strength = np.stack([NOISE[2] * fractal(x, z, seed, f"part_{name}", *NOISE[:2]) + RAGGED[2] * fractal(x, z, seed, f"part_edge_{name}", *RAGGED[:2])
                             + sum(much * there(cause) for cause, much in part["likes"].items()) for _, name, part in shared]).astype(np.float32)
        free = land & ~by_hand
        strength += _to_share(strength[:, wood & free], np.array([part["share"] for *_, part in shared]))[:, None, None]
        numbers = np.array([number for number, *_ in shared], np.uint8)
        lies = np.where(by_hand, lies, numbers[strength.argmax(axis=0)])
        lies = _without_crumbs(np.where(land, lies, 0), by_hand, grid.pixel)
    return np.where(land, lies, 0).astype(np.uint8)


def _to_share(strength, share):
    """What has to be added to the [strength] of each part at some places, so that each is the strongest on its [share] of them."""
    share = share / share.sum()
    more = np.zeros(len(share))
    if strength.shape[1]:
        strength = strength[:, ::max(strength.shape[1] // 60000, 1)]
        for step in range(120):
            found = np.bincount((strength + more[:, None]).argmax(axis=0), minlength=len(share)) / strength.shape[1]
            more += (0.7 if step < 60 else 0.25) * np.log((share + 0.002) / (found + 0.002))
    return more - more.mean()


def _is_crumb(lies, pixel):
    """Which places of [lies] are of a piece that is smaller than SMALLEST."""
    crumbs = np.zeros(lies.shape, bool)
    for number in np.unique(lies[lies > 0]):
        pieces, count = ndimage.label(lies == number)
        small = np.bincount(pieces.ravel(), minlength=count + 1) * pixel * pixel < SMALLEST
        small[0] = False
        crumbs |= small[pieces]
    return crumbs


def _without_crumbs(lies, by_hand, pixel):
    """[lies] with each crumb given to what lies round it."""
    for _ in range(3):
        crumbs = _is_crumb(lies, pixel) & ~by_hand
        if not crumbs.any() or not (lies[~crumbs] > 0).any():
            break
        nearest = ndimage.distance_transform_edt(crumbs | (lies == 0), return_distances=False, return_indices=True)
        lies = np.where(crumbs, lies[tuple(nearest)], lies)
    return lies


def build(folder, forests, layout, painter, ground, woods, draws=True):
    """Lays the parts of all [forests] of the settings out in the world in [folder], and the glades in them, writes them there and returns the Parts,
    forest -> part -> its share, and the Glades. With [draws] it makes pictures of them too."""
    names, grounds, maps, shares, draw = [], [], {}, {}, {}
    kinds = [(forest, kind) for forest, settings in forests.items() if settings["glades"] for kind in settings["glades"]["kinds"]]
    opened = glades.Glades(kinds, [{**forests[forest]["ground"], **forests[forest]["glades"]["kinds"][kind]["ground"]} for forest, kind in kinds], [])
    out = os.path.join(folder, "parts")
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out)
    first, laid = 0, []
    for forest, settings in forests.items():
        found = woods.land_of(forest, CELL) if settings["parts"] else None
        if found is not None:
            laid.append((forest, settings, *found, first))
            first += len(settings["parts"])

    def lay_one(forest, settings, mine, grid, first):
        seen_from = grids.Grid(grid.x0, grid.z0, WIDE, (grid.count - 1) // round(WIDE / CELL) + 1)
        there, height = land_seen(painter, ground, folder, seen_from)
        land, wood = woods.on(mine, grid), woods.on(mine if forest in woods.areas else mine & woods.wood, grid)
        lies, in_it = lay_out(settings["parts"], settings["seed"], grid, lambda name: grids.Layer(seen_from, there[name]).at(grid, 1), land, wood), []
        if settings["glades"]:
            slope = np.degrees(np.arctan(np.hypot(*np.gradient(ndimage.gaussian_filter(height, SLOPE_OVER / WIDE), WIDE))))
            closed = wood & _is_free(grid, grids.Layer(seen_from, height).at(grid, 1), painter, layout)
            in_it = glades.lay(forest, settings["glades"], settings["parts"], settings["seed"], grid, lies, ndimage.distance_transform_edt(closed) * grid.pixel,
                               grids.Layer(seen_from, slope).at(grid, 1), lambda name: grids.Layer(seen_from, there[name]).at(grid, 1), [line[:, :2] for line in painter.brooks])
        return wood, height, seen_from, lies, in_it

    for (forest, settings, mine, grid, first), (wood, height, seen_from, lies, in_it) in zip(laid, grids.at_once(lambda job: lay_one(*job), laid)):
        names += [(forest, part) for part in settings["parts"]]
        grounds += [{**settings["ground"], **part["ground"]} for part in settings["parts"].values()]
        shares[forest] = dict(zip(settings["parts"], np.bincount(lies[wood], minlength=len(settings["parts"]) + 1)[1:] / max(wood.sum(), 1)))
        opened.list += in_it
        lies = np.where(lies > 0, lies + first, 0).astype(np.uint8)
        maps[forest] = (grid, lies)
        tiles.save(os.path.join(out, f"{forest}.npy"), lies)

        def drawn(lies, opened, forest=forest, grid=grid, first=first, names=list(settings["parts"]), height=grids.Layer(seen_from, height), wood=wood):
            share = dict(zip(names, np.bincount(np.maximum(lies[wood].astype(int) - first, 0), minlength=len(names) + 1)[1:] / max(wood.sum(), 1)))
            picture(os.path.join(out, f"{forest}.jpg"), grid, lies, first, names, share, height, painter, folder, layout,
                    opened.over(grid, forest)[0] < 0.0, sum(glade["forest"] == forest for glade in opened.list))

        if draws:
            draw[forest] = drawn
            drawn(lies, opened)
    if len(names) + len(kinds) >= MOST:
        raise ValueError(f"forests.json has {len(names)} parts in this world and {len(kinds)} kinds of glades, and there can be {MOST - 1} together")
    apart = [forest for forest in maps if forest in woods.areas]
    sharp = [number for number, (forest, part) in enumerate(names, 1) if forests[forest]["parts"][part]["sharp"]]
    facts = {"apart": apart, "parts": [{"forest": forest, "id": part, "ground": ground} for (forest, part), ground in zip(names, grounds)], "sharp": sharp,
             "maps": [{"forest": forest, "x": grid.x0, "z": grid.z0, "cell": grid.pixel, "count": grid.count} for forest, (grid, _) in maps.items()]}
    glades.write(folder, opened)
    with open(os.path.join(out, "parts.json"), "w", encoding="utf-8") as f:
        json.dump(facts, f, indent=1)
        f.write("\n")
    parts = Parts(names, maps, grounds, apart, sharp)
    parts.draw = draw
    return parts, shares, opened


def _is_free(grid, height, painter, layout):
    """Where on [grid] there is no lake, river or settlement; the ground has this [height]."""
    x, z = grid.places()
    free = height > np.maximum(painter.lake_level_at(x, z), painter.sea_level)
    if painter.rivers:
        free &= _away(painter.rivers, grid) > max(line[:, 2].max() for line in painter.rivers) / 2.0
    for place in layout.get("settlements", []):
        if not place.get("underground"):
            x0, z0, x1, z1 = settlements.bounds(place)
            free &= (x < x0) | (x > x1) | (z < z0) | (z > z1)
    return free


def read(folder, seed=None):
    """The Parts in the world in [folder], or None when none are built there; with a [seed] their borders are wide and ragged."""
    path = os.path.join(folder, "parts", "parts.json")
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8") as f:
        facts = json.load(f)
    maps = {one["forest"]: (grids.Grid(one["x"], one["z"], one["cell"], one["count"]), np.load(os.path.join(folder, "parts", f"{one['forest']}.npy")))
            for one in facts["maps"]}
    return Parts([(part["forest"], part["id"]) for part in facts["parts"]], maps, [part["ground"] for part in facts["parts"]], facts.get("apart", []), facts.get("sharp", []), seed)


def picture(path, grid, lies, first, names, shares, height, painter, folder, layout, is_glade, count):
    """The map of a forest's parts, a pixel for each place: with the shade of the land, the water, the roads, what has a name, the names of the parts, and
    the glades, [count] of them, which are where [is_glade] is true."""
    colours = np.array([(238, 232, 214)] + [COLOURS[i % len(COLOURS)] for i in range(len(names))], np.float64)
    here = np.where(lies > first, lies - first, 0)
    shown = np.where(is_glade[..., None], np.array(GLADE_COLOUR, np.float64), colours[here])
    shown[is_glade ^ ndimage.binary_dilation(is_glade, iterations=2)] = render.INK
    image = Image.fromarray(np.clip(shown * ground_views._light(height.at(grid, 1), grid.pixel), 0, 255).astype(np.uint8), "RGB")
    rows, columns = (np.flatnonzero((here > 0).any(axis=axis))[[0, -1]] for axis in (1, 0))
    # A small one is drawn larger, so that what is written on it fits.
    zoom = 1 if columns[1] - columns[0] >= LEGEND else 2
    image = image.resize((image.width * zoom, image.height * zoom), Image.NEAREST)
    draw = ImageDraw.Draw(image)

    def at(places):
        return [((x - grid.x0) / grid.pixel * zoom, (z - grid.z0) / grid.pixel * zoom) for x, z in places]

    for line in painter.brooks:
        draw.line(at(line[:, :2]), fill=render.BROOK_COLOUR, width=1)
    for line in painter.rivers:
        draw.line(at(line[:, :2]), fill=render.WATER_COLOUR, width=3)
    for _, line in roads.read(os.path.join(folder, "ground")):
        draw.line(at(line[:, [roads.X, roads.Z]]), fill=(250, 214, 60), width=2)
    for place in layout.get("settlements", []):
        if not place.get("underground") and "at" in place:
            (x, z), = at([place["at"]])
            draw.ellipse([x - 5, z - 5, x + 5, z + 5], fill=(255, 255, 255), outline=render.INK)
            draw.text((x + 8, z - 8), place["id"], font=render._font(17), fill=(255, 255, 255), stroke_width=2, stroke_fill=render.INK)
    image = image.crop(tuple(int(v) * zoom for v in (columns[0], rows[0], columns[1] + 1, rows[1] + 1)))
    line = 24
    legend = [(name.replace("_", " ") + f", {100 * shares[name]:.0f} %", colours[i + 1]) for i, name in enumerate(names)]
    legend += [(f"{count} glades", GLADE_COLOUR)] if count else []
    wide = max(image.width, LEGEND)
    sheet = Image.new("RGB", (wide, image.height + line * (-(-len(legend) // 4)) + 12), render.PAPER)
    sheet.paste(image, (0, 0))
    draw = ImageDraw.Draw(sheet)
    for i, (text, colour) in enumerate(legend):
        x, y = 8 + i % 4 * wide // 4, image.height + 6 + i // 4 * line
        draw.rectangle([x, y, x + 26, y + 17], fill=tuple(int(v) for v in colour), outline=render.INK)
        draw.text((x + 34, y), text, font=render._font(16), fill=render.INK)
    sheet.save(path, quality=90)

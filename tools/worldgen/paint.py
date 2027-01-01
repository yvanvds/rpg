"""Which ground lies where in the game (build_regions.py): from
the biomes of the coarse map, how steep the ground is, how high, and the water.
It needs scipy and numba.

The land decides (#306): causes.py says how wet a place is, whether it is a hollow or a
ridge and so on, and data/world/ground_causes.json which grounds that favours. Those of the
biomes round a place compete, with noise that only breaks up their edges, and the strongest
lies there. Over that come the coasts and the shores of the lakes, bare earth on slopes, scree on those of
the mountains and at the foot of cliffs, rock where it is steep or high, snow above that, and the banks
of the rivers and brooks: beds.py says which ground those are, and what lies in the water (#307). The
two heaviest are painted, as Terrain3D does it: a base, an overlay, and how much of
the overlay shows. A colour laid over all of it varies the shade. What a ground looks like is not
known here: it is a family of textures, mixed by data/world/ground_mix.json. Beside water the
one is a bed and the other what lies on the bank, and the colour's blue says how far it is to the
edge, so that the shader can draw a brook that is narrower than a pixel here. So it is with a road
(#382; roads.py): the red says how far its middle is. The ground's shader
is told how damp a place is, how much loose soil and leaves gathered there, and how many stones, so
that it mixes by the same causes. The parts of the forests (#424; forest_parts.py) do as the causes do, each where it lies,
and so do the glades in them (#423; glades.py).

What is painted at a place depends on that place only, never on the region.
"""

import json
import os

import numpy as np
from scipy import ndimage

import beds
import borders
import causes
import clearings
import courses
import farmland
import forest_parts
import glades
import grids
import guards
import rests
import ribbons
import roads
import runoff
import small_lakes
import streams
import tiles
from noise import fractal, smoothstep

# The grounds, by number: their order in the file that says how each of them is mixed.
MIX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "world", "ground_mix.json")
with open(MIX, encoding="utf-8") as _mix:
    GROUNDS = list(json.load(_mix)["painted"])
NUMBER = {name: i for i, name in enumerate(GROUNDS)}

# The land's biomes compete with each other round their borders: how far the share of each is spread, in metres,
# and what counts for one that is nowhere near.
SPREAD, NOWHERE = 125.0, 0.004
# The noise in which the grounds compete, for each its own: (metres long, octaves, how strong).
COMPETE = ((260.0, 3, 5.0), (52.0, 4, 3.0))
SHARP = 3.6  # how sharp the borders between them are
LESS_EARTH = 0.01  # times the earth that shows between the leaves, where a wood thins out and they are gone: there it is grass
UNLESS_FAVOURED = -20.0  # a patch that is weaker than this is only where something favours it as strongly, as a part of a forest can
STRONGEST = 80.0  # what is stronger yet is as strong as this: its exponent would be too large a number
# Firs take over from leaf trees where it is cold: from where, and up to where, in metres of
# height. Each metre to the north counts as so much height, and noise moves it by so much.
FIRS, NORTH, FIRS_RAGGED = (265.0, 305.0), 0.05, 45.0

BARE = (25.0, 33.0)  # degrees: from where, and up to where, earth or scree shows on a slope
STEEP = (34.0, 42.0)  # and rock
SCREE = (-190.0, -90.0)  # metres from the rock line: from where, and up to where, the bare slopes are scree
SNOW_SLIDES = (44.0, 54.0)  # and snow does not stay
ROUGH = 6.0  # degrees by which noise moves those borders
# Metres by which it moves the rock and the snow line: over 500 m, as terrain.py does, and over 60 m.
SNOW_LINE, SNOW_EDGE = 60.0, 85.0
LINE_EDGE = (120.0, 45.0)  # metres of height over which rock and snow set in
SCREE_IN = 0.75  # how much of the rock above its line is scree, in a hollow
WET_AT = 2.5  # metres above the sea up to which a coast reaches, for which the noise below is made
UNDER_SEA = (-4.5, -2.0)  # metres above the sea: deeper than the last its bed goes over into sand
LAKE_NEAR = 5  # pixels of the coarse map round a lake that can be its shore
LAKE_SHORE = 0.55  # metres above a lake that its shore goes on, on average: in places not at all
SMALL_SHORE, SMALL_RISES = 14.0, 0.12  # metres round a small lake that can be its shore, and how much higher its ground counts there for each of them
SILT = (1.0, 3.6)  # metres deep: from there on there is silt in a lake, and only that
# How far a bank goes on beside the water, in metres, and so many more for each metre that it is wide, up to the last.
BANK = (1.2, 0.2, 7.0)
UNEVEN_BANK = ((17.0, 2, 2.4), (4.5, 2, 1.2))  # the noise that makes it more or less: in places the turf goes down to the water
SELDOM = 0.95  # how well a bank has to fit, or it lies only where the noise is high
ROCKY = (0.42, 0.75)  # tangents of the land from where to where the banks are rock, as in a gorge
SPRING_STONES = 3.0  # metres round a spring that are stones
# A rill (#291): how much of it is stones and earth, where it is nearly a brook. In patches: from the air a whole one is a line.
RILL_STONES, RILL_EARTH = 0.6, 0.8
# By how far across the water a place is, as beds.py has it: up to the first there may be an edge between it and the next, and
# below the second there is none.
EDGE_SHOWS, UNDER_WATER = 5.9, -0.85
# How much of the ring of a guard tree (#460) is bare earth, and what lies there: no turf grows where it is as dry and as swept as this.
BEATEN, BEATEN_LOOK = 0.97, {"loose": -1.0, "stones": 0.35, "damp": -1.0}
MOUTH = (0.1, 2.0)  # metres above the sea: a river as low as the first has the bed of the sea, and only above the second its own
# What a field round a town is painted as (#496; farmland.GROUNDS), and how much of that: earth where a plough went, in fallow land in patches, and grass where it is manured and cut or grazed.
# And what lies there: how damp and stony it looks.
FIELDS = {"ploughed": ("earth", 0.96), "fallow": ("earth", 0.62), "green": ("grassland", 0.9), "damp": ("grassland", 0.95),
          # And the land of a town (#497): geese graze it, and people carry water and muck there.
          "town": ("grassland", 0.9)}
FIELDS_LOOK = {"ploughed": {"loose": -0.5, "stones": -0.2, "damp": 0.05}, "fallow": {"loose": -0.5, "stones": 0.1, "damp": 0.0}, "green": {"loose": -0.8, "stones": -0.2, "damp": 0.15}, "damp": {"loose": -0.8, "stones": -0.25, "damp": 0.45},
               "town": {"loose": -0.5, "stones": 0.0, "damp": 0.2}}
# What each surface of roads.py is painted as.
ROADS = {"cobbles": "cobbles", "earth": "road", "trail": "trail", "track": "track", "deer_path": "deer_path", "mountain_path": "mountain_path"}
# And what those are where the land is desert (#397): on how much of the ground, and by how much noise of 9 m moves that.
IN_DESERT, DESERT_FROM, DESERT_RAGGED = {"road": "desert_road", "track": "desert_track"}, 0.5, 0.35
# How far across a road a place is, in halves of its width: at most, and where there is none near. The shader and
# the grass have it too. And metres beside a road that it is painted, for the shader reads what lies there a bit aside.
NO_ROAD, BESIDE_ROAD = 4.0, 3.3


class Drained(tiles.Tiles):
    """How much water runs through each place, in files as those of the heights."""

    def height_path(self, name):
        return os.path.join(self.folder, f"drained_{name}.npy")


class Painter:
    def __init__(self, folder, with_parts=False):
        """Of the world that is built in [folder]; [with_parts] of its forests and their glades, if build_trees.py has laid them out."""
        with open(os.path.join(folder, "map.json"), encoding="utf-8") as f:
            facts = json.load(f)
        with open(os.path.join(folder, "ground", "water.json"), encoding="utf-8") as f:
            water = json.load(f)
        self.size, self.pixel, self.seed, self.sea_level = facts["size"], facts["pixel"], facts["seed"], facts["sea_level"]
        self.rock_above, self.snow_above = facts["rock_above"], facts["snow_above"]
        biome = np.load(os.path.join(folder, "biome.npy"))
        self.biomes = facts["biomes"]
        self.sea = biome == self.biomes.index("sea") if "sea" in self.biomes else np.zeros(biome.shape, bool)
        self.settings = causes.read_settings(GROUNDS)
        self.parts, self.glades, self.edges, self.fields, self.towns = None, None, None, None, None
        if with_parts:
            self.go_by(forest_parts.read(folder, self.seed), glades.read(folder), borders.read(folder, self.seed))
        # The share of each biome in the land round a place, as if the sea and the lakes were land too.
        shares = {name: biome == number for number, name in enumerate(self.biomes) if name in self.settings["biomes"]}
        missing = set(self.biomes) - set(shares) - {"sea", "lake"}
        if missing:
            raise ValueError(f"data/world/ground_causes.json has no biome {', '.join(sorted(missing))}")
        spread = {name: ndimage.gaussian_filter(share.astype(np.float64), SPREAD / self.pixel) for name, share in shares.items()}
        land = sum(spread.values()) + 1e-9
        self.shares = {name: (share / land).astype(np.float32) for name, share in spread.items() if shares[name].any()}
        self.causes = causes.Causes(folder, self.settings, self.rock_above, self._wood)
        self.margin = self.causes.margin
        self.water = beds.read_settings(GROUNDS, self.biomes)
        self.beds = list(self.water["beds"])
        mean = self.causes.mean
        behind = beds.land_behind(mean.values, mean.grid.pixel, self.sea_level, self.causes.steep.values)
        self.behind = grids.Layer(mean.grid, behind)
        columns = [water["river_columns"].index(name) for name in courses.COLUMNS]
        # Of each point of a river and of a brook, after its place: the width, the level, how much it bends, whether it is a brook
        # and whether its spring is there, and how well each bed fits.
        self.rivers, self.brooks = [], []
        for river in water["rivers"]:
            line = np.array(river["points"], np.float64)[:, columns]
            self.rivers.append(self._line(line[:, [courses.X, courses.Z, courses.WIDTH, courses.LEVEL]], courses.fall_of(line), courses.bend_of(line), 0.0))
        for _, _, line in ribbons.read(os.path.join(folder, "ground"), water):
            spring = np.clip(1.0 - np.arange(len(line)) * streams.STEP / SPRING_STONES, 0.0, 1.0)
            self.brooks.append(self._line(line[:, [streams.X, streams.Z, streams.WIDTH, streams.LEVEL]], beds.brook_fall(line), beds.brook_bend(line), spring))
        # Each road: x, z and its width, and which ground it is.
        self.roads = [(line[:, [roads.X, roads.Z, roads.WIDTH]], NUMBER[ROADS[road["surface"]]]) for road, line in roads.read(os.path.join(folder, "ground"))]
        if with_parts:
            # And the paths in the settlements, which go on from them (#442).
            self.roads += [(line, NUMBER[ROADS[surface]]) for surface, line in clearings.read_paths(folder)]
        settings = streams.read_settings()
        self.rill, self.brook = settings["rill"], settings["stream"]
        self.drained = Drained.built(os.path.join(folder, "ground"))[0]
        # The level of the lake near each pixel, or far below everything.
        numbers = {name: int(number) for number, name in facts["features"].items()}
        features = np.load(os.path.join(folder, "feature.npy"))
        self.lake_level = np.full(biome.shape, -1e6, np.float32)
        for lake in water["lakes"]:
            here = (biome == self.biomes.index("lake")) & (features == numbers[lake["id"]])
            self.lake_level[ndimage.binary_dilation(here, iterations=LAKE_NEAR)] = lake["level"]
        # What the guard trees beat bare.
        # What a guard tree beats bare, and where people rest.
        self.rings = np.concatenate([guards.rings(), rests.rings()]) if with_parts else []
        # And the small ones, to the metre.
        self.small_lakes = small_lakes.Built(os.path.join(folder, "ground"), water)
        self.small_kinds = [lake["ground"] for lake in self.small_lakes.lakes]
        self.settings["causes"].update(self.small_lakes.as_causes())

    def with_fields(self, fields):
        """Has the [fields] round the towns, a farmland.Built, be ploughed, their footpaths trodden, and their tracks driven on."""
        self.fields = fields
        self.roads += [(line, NUMBER[ROADS["trail"]]) for line in fields.paths()] + [(line, NUMBER[ROADS["track"]]) for line in fields.tracks()]

    def with_towns(self, of):
        """Has the streets of the towns, a towns.Built, be roads, and the land between their houses green."""
        self.towns = of
        self.roads += [(line, NUMBER[ROADS[surface]]) for surface, line in of.streets()]

    def go_by(self, parts, opened=None, edges=None):
        """Has the [parts] of the forests decide too on what lies there, the glades [opened] in them, and their [edges]; None for none."""
        self.parts, self.glades, self.edges = parts, opened, edges
        self.settings["causes"].update({name: {} for name in borders.GROUND})
        for some in (parts, opened):
            if some is not None:
                self.settings["causes"].update(some.as_causes())

    def causes_at(self, grid, height):
        """What decides at each place of [grid]: name -> how much, 0 to 1; the causes, and the parts of the forests up to the edge of the
        wood. [height] goes on [margin] metres on every side."""
        there = self.causes.at(grid, height)
        edges = self.edges.on(grid) if self.edges is not None else {}
        there.update(edges)
        if self.parts is not None:
            in_glades = self.glades.on(grid) if self.glades is not None else {}
            there.update(self.of_parts(grid, self.parts, edges, in_glades))
            there.update(in_glades)
        there.update(self.small_lakes.on(grid, self.seed))
        return there

    def of_parts(self, grid, parts, edges, in_glades=None):
        """What the [parts] of the forests are at each place, up to the edge of the wood. In a glade it is that which decides, and no longer the part; and where the wood thins out
        nothing is as it is in its parts."""
        closed = 1.0 - sum(in_glades.values()) if in_glades else 1.0
        if "thinned" in edges:
            closed = closed * (1.0 - edges["thinned"])
        wood, anywhere = self._wood(grid), parts.in_the_open()
        return {name: much * closed * (1.0 if name in anywhere else wood) for name, much in parts.on(grid).items()}

    def _coarse_at(self, layer, x, z, order=1):
        at = [(v + self.size / 2) / self.pixel - 0.5 for v in (z, x)]
        return ndimage.map_coordinates(layer, at, output=np.float32, order=order, mode="nearest")

    def lake_level_at(self, x, z):
        """The level of the lake that each place is in or near, large or small, or far below everything."""
        return np.maximum(self._coarse_at(self.lake_level, x, z, 0), self.small_lakes.level_at(x, z))

    def _wood(self, grid):
        return self._coarse_at(self.shares["forest"], *grid.places()) if "forest" in self.shares else np.zeros(grid.shape, np.float32)

    def _shares_at(self, x, z):
        return {name: self._coarse_at(layer, x, z) for name, layer in self.shares.items()}

    def _line(self, points, fall, bend, spring):
        fits = beds.scores(self.water["beds"], self._shares_at(points[:, 0], points[:, 1]), fall=fall, width=points[:, 2])
        return np.column_stack([points, bend, np.broadcast_to(spring, len(points)), fits.T])

    def _water_at(self, grid, height):
        """What the nearest river or brook is to each place of [grid], where the ground has this [height]:
        (metres to the edge of its water, below 0 in it and infinity when it is far; the place across it, as beds.py has
        it; its width; its level; how much the place lies in a bend; whether it is at a spring; how well each bed fits;
        and which places lie so near a brook that its bed may show there)."""
        shape = grid.shape
        edge, across = np.full(shape, np.inf), np.full(shape, beds.FARTHEST)
        found = np.zeros((4 + len(self.beds), *shape))
        shows = np.zeros(shape, bool)
        for lines, brook in ((self.rivers, False), (self.brooks, True)):
            for line in lines:
                reach = float(line[:, 2].max() / 2 + 3 * BANK[2])
                if not runoff.is_near(line, grid.x0, grid.z0, grid.pixel, grid.count, reach):
                    continue
                away, values = runoff.along_line(line, float(grid.x0), float(grid.z0), float(grid.pixel), grid.count, reach)
                near = np.isfinite(away)
                width, side = values[..., 0], values[..., -1]
                if brook:
                    to_edge = away - np.maximum(width / 2, beds.NARROWEST)
                    at = np.where(near, beds.across_brook(np.where(near, away, 0.0), side, width), beds.FARTHEST)
                    # As far as a square of the grid that its edge comes into.
                    shows |= to_edge < 0.4 * beds.WIDEST + np.sqrt(2.0) * grid.pixel
                else:
                    to_edge = away - width / 2
                    # Land far from it that is lower than it is no part of its bed.
                    at = beds.across_level(height, values[..., 1]) + beds.FARTHEST * smoothstep((to_edge - 4.0) / 6.0)
                    at = np.where(near, np.minimum(at, beds.FARTHEST), beds.FARTHEST)
                nearer = to_edge < edge
                values[..., 2] *= side
                found = np.where(nearer, np.moveaxis(values[..., :-1], -1, 0), found)
                edge = np.where(nearer, to_edge, edge)
                across = np.where(np.abs(at) < np.abs(across), at, across)
        width, level, bend, spring, *fits = found
        return edge, across, width, level, bend, spring, np.array(fits), shows

    def _road_at(self, grid):
        """What the nearest road is to each place of [grid]: (the place across it, 0 in its middle, 1 at its edge, below 0 to its
        left and NO_ROAD where there is none near; and the number of its ground, or -1 where it is not painted)."""
        across, ground = np.full(grid.shape, NO_ROAD), np.full(grid.shape, -1)
        for line, number in self.roads:
            half = float(line[:, 2].max()) / 2
            reach = max(NO_ROAD * half, half + BESIDE_ROAD)
            if not runoff.is_near(line, grid.x0, grid.z0, grid.pixel, grid.count, reach):
                continue
            away, values = runoff.along_line(line, float(grid.x0), float(grid.z0), float(grid.pixel), grid.count, reach)
            away = np.where(np.isfinite(away), away, 1e6)
            at = np.minimum(away / half, NO_ROAD)
            nearer = at < np.abs(across)
            across = np.where(nearer, np.where(values[..., -1] < 0, -at, at), across)
            ground = np.where((nearer | (ground < 0)) & (away <= half + BESIDE_ROAD), number, ground)
        return across, ground

    def _beaten(self, x, z):
        """How much of the ground there a guard tree has beaten bare, 0 to 1."""
        return guards.beaten(self.rings, x, z, lambda channel, wavelength, octaves: fractal(x, z, self.seed, channel, wavelength, octaves))

    def _farmed(self, grid):
        """What the land of the towns and the fields round them are at each place of [grid]: of each of farmland.GROUNDS that is there its name, and how much of it, 0 to 1."""
        lies = self.fields.on(grid, "lies") if self.fields is not None else np.zeros(1, np.uint8)
        kept = self.towns.kept_at(grid) if self.towns is not None else np.zeros(1, np.float32)
        if not lies.any() and not kept.any():
            return []
        patchy = smoothstep(0.62 + 1.3 * fractal(*grid.places(), self.seed, "fallow", 11.0, 3))
        in_town = [("town", kept * FIELDS["town"][1] * (0.7 + 0.3 * patchy))] if kept.any() else []
        return in_town + [(name, (lies == number) * FIELDS[name][1] * (1.0 if name == "ploughed" else patchy if name == "fallow" else 0.65 + 0.35 * patchy))
                for number, name in enumerate(farmland.GROUNDS, 1) if (lies == number).any()]

    def _rills(self, grid):
        """How much each place is a rill, 0 to 1."""
        # With what lies round it, for a rill is wider than the one line of pixels in which it runs.
        drained = np.nan_to_num(self.drained.read(grids.Grid(grid.x0 - grid.pixel, grid.z0 - grid.pixel, grid.pixel, grid.count + 2)))
        rill = np.where(drained > self.rill, 0.55 + 0.45 * smoothstep((drained - self.rill) / (self.brook - self.rill)), 0.0)
        return np.maximum(rill, 0.55 * ndimage.maximum_filter(rill, 3))[1:-1, 1:-1]

    def _compete(self, x, z, there, noise, height):
        """The weight of each ground of the biomes round a place, together 1."""
        found, strength = np.zeros((len(GROUNDS), *x.shape), np.float32), {}

        def lay(name, share, more):
            if name not in strength:
                strength[name] = (sum(strong * noise(f"compete_{name}_{i}", long, octaves) for i, (long, octaves, strong) in enumerate(COMPETE))
                                  + causes.sum_of(there, self.settings, name))
            found[NUMBER[name]] += np.exp(np.minimum(SHARP * (share + strength[name] + more), STRONGEST))

        for biome, layer in self.shares.items():
            share = self._coarse_at(layer, x, z)
            if share.max() <= NOWHERE:
                continue
            share = np.where(share > NOWHERE, np.log(np.maximum(share, NOWHERE)), -np.inf)
            lay(self.settings["biomes"][biome]["cover"], share, 0.0)
            for name, less in self.settings["biomes"][biome].get("patches", {}).items():
                if less > UNLESS_FAVOURED or np.max(causes.sum_of(there, self.settings, name)) > -less / 2:
                    lay(name, share, less)
        if any(name in there for name in borders.GROUND):
            _at_the_edge(found, *(there.get(name, np.float32(0.0)) for name in borders.GROUND))
        woods = found[NUMBER["leaf_wood"]]
        if woods.any():
            firs = _between(height - NORTH * z + FIRS_RAGGED * noise("firs", 260.0, 4) + causes.sum_of(there, self.settings, "firs"), FIRS)
            found[NUMBER["fir_wood"]] += woods * firs
            found[NUMBER["leaf_wood"]] = woods * (1.0 - firs)
        total = found.sum(axis=0)
        # Far out at sea there is no land to go by.
        found[NUMBER["beach"]] += total <= 0.0
        return found / np.where(total > 0.0, total, 1.0)

    def weights(self, grid, height, slope, there):
        """(The weight of each of GROUNDS at each place of [grid], where the ground has this [height] and [slope],
        in degrees, and [there] is what causes.py says of it: those of the land, and those of the beds; how much a brook
        or a rill wets it, 0 to 1; the place across the water, as beds.py has it; which places lie by a brook;
        and how much of the land is desert, under rock, scree and banks too)."""
        x, z = grid.places()

        def noise(channel, wavelength, octaves):
            return fractal(x, z, self.seed, channel, wavelength, octaves)

        found = self._compete(x, z, there, noise, height)
        desert = found[NUMBER["desert"]] + found[NUMBER["desert_pan"]]

        def lay(what, share):
            """[what] over what is there, on this share of the ground: a ground, or a part for each of more of them, together 1."""
            nonlocal found
            found = found * (1.0 - share)
            for name, part in what.items() if isinstance(what, dict) else [(what, 1.0)]:
                found[NUMBER[name]] += part * share

        rough = ROUGH * noise("crags", 24.0, 3)
        shares = self._shares_at(x, z)
        lies = np.zeros((len(self.beds), *grid.shape), np.float32)  # How much of each bed.
        coast = self._lay_coast(lay, noise, height, shares, grid)
        across = self._lay_shores(lay, noise, height, shares, grid, lies)
        sandy = np.minimum(found[[NUMBER[name] for name in ("beach", "desert", "desert_pan")]].sum(axis=0) + coast, 1.0)
        # The rock and the snow line, higher on level ground.
        ragged = height + SNOW_LINE * noise("snow_line", 500.0, 4) + SNOW_EDGE * noise("snow_edge", 60.0, 4)
        open_slope, high = _between(slope + rough, BARE) * (1.0 - sandy), _between(ragged - self.rock_above, SCREE)
        lay("earth", 0.75 * open_slope * (1.0 - high))
        lay("scree", open_slope * high)
        rock = smoothstep((ragged + causes.sum_of(there, self.settings, "rock") + 2.0 * np.clip(slope - 25.0, -25.0, 25.0) - self.rock_above) / LINE_EDGE[0] + 0.5)
        lay("rock", rock)
        # What falls off the rock lies in its hollows, and at its foot.
        lay("scree", SCREE_IN * rock * there["hollow"])
        lay("scree", smoothstep(there["cliff_foot"] * (1.3 + 1.8 * noise("scree", 30.0, 4))))
        lay("rock", _between(slope + rough - causes.sum_of(there, self.settings, "steep"), STEEP))
        lay("snow", smoothstep((ragged + causes.sum_of(there, self.settings, "snow") - self.snow_above) / LINE_EDGE[1] + 0.5) * (1.0 - _between(slope + rough, SNOW_SLIDES)))
        lay("earth", BEATEN * self._beaten(x, z))
        for name, share in self._farmed(grid):
            lay(FIELDS[name][0], share)
        # The brooks and the rills. Snow lies over the smallest.
        edge, by_river, width, level, bend, spring, fits, by_brook = self._water_at(grid, height)
        across = np.where(np.abs(by_river) < np.abs(across), by_river, across)
        dry = np.float32(1.0) - found[NUMBER["snow"]] * 0.6
        rills = np.where(edge > 0, self._rills(grid), 0.0) * dry
        patchy = rills * smoothstep(0.85 + 1.5 * noise("bare", 38.0, 4) + 0.7 * noise("bare_near", 7.0, 2))
        lay("earth", RILL_EARTH * patchy * (1.0 - sandy))
        lay("gravel_bar", RILL_STONES * patchy * (0.3 + 0.7 * _between(slope, (4.0, 16.0))))
        wets = 0.7 * rills
        near = np.isfinite(edge)
        if near.any():
            wets = np.maximum(wets, np.where(near, smoothstep((1.6 - np.where(near, edge, 0.0)) / 1.6), 0.0))
            parts = beds.share_out(fits, self.beds, noise, beds.ALONG)
            # The sea bed has no river in it: the bed ends in what lies there.
            bare = smoothstep((level + 0.03 * rough - self.sea_level - MOUTH[0]) / (MOUTH[1] - MOUTH[0]))
            in_river = bare * smoothstep((beds.FARTHEST - np.abs(by_river)) / 2.0 + by_brook) * near
            stony = np.zeros(len(self.beds))
            stony[self.beds.index("river_stones")] = 1.0
            at_spring = smoothstep(2.0 * spring)
            parts = parts * (1.0 - at_spring) + stony[:, None, None] * at_spring
            lies = lies * (1.0 - in_river) + parts * in_river
            self._lay_banks(lay, noise, grid, height, there, shares, np.where(near, edge, 1e3), width, level, bend, bare * near, spring, parts)
        return found, lies, wets, across, by_brook, desert

    def _lay_coast(self, lay, noise, height, shares, grid):
        """The coasts of the sea, by the land behind them. Returns how much of each place is one."""
        kinds = self.water["coasts"]
        if height.min() > self.sea_level + 8.0:
            return np.float32(0.0)
        parts = beds.share_out(beds.scores(kinds, shares, steep=self.behind.at(grid, 1)), [f"coast_{name}" for name in kinds], noise, beds.ROUND)
        uneven = 1.0 + 1.6 * noise("beach", 40.0, 2)
        size = sum(part * kind["up_to"] for part, kind in zip(parts, kinds.values())) / WET_AT
        there = smoothstep((self.sea_level + (WET_AT + uneven) * size - height) / (1.6 * size))
        # Deep down it is sand all round.
        deep = 1.0 - _between(height - self.sea_level + noise("sea_bed", 30.0, 3), UNDER_SEA)
        sand = list(kinds).index("beach")
        parts = parts * (1.0 - deep)
        parts[sand] += deep
        lay(dict(zip(kinds, parts)), there)
        return there

    def _lay_shores(self, lay, noise, height, shares, grid, lies):
        """The shores of the lakes, and into [lies] their beds. Returns the place across them, as beds.py has it."""
        level = self._coarse_at(self.lake_level, *grid.places(), 0)
        inside, which = self.small_lakes.at(*grid.places(), SMALL_SHORE)
        small = which >= 0
        if level.max() < -1e5 and not small.any():
            return np.full(grid.shape, beds.FARTHEST)
        kinds = self.water["lakes"]
        fits = beds.scores(kinds, shares, steep=self.behind.at(grid, 1))
        above = height - level
        if small.any():
            # By how far it is from its shore too: behind the low rim of a pond the land can lie lower than its water.
            level = np.where(small, np.array([lake["level"] for lake in self.small_lakes.lakes])[which], level)
            above = np.where(small, height - level, above)
            above = np.where(small & (inside <= 0.0), np.maximum(above, 0.0) + SMALL_RISES * np.maximum(-inside, 0.0), above)
            liked = np.array([[lake.get(name, 0.0) for lake in self.small_kinds] for name in kinds])
            fits = [fit + np.where(small, some[which], 0.0) for fit, some in zip(fits, liked)]
        parts = beds.share_out(fits, [f"lake_{name}" for name in kinds], noise, beds.ROUND)
        up_to = LAKE_SHORE * (0.8 + 2.4 * noise("lake_shore", 34.0, 2) + 1.2 * noise("lake_edge", 6.0, 2))
        lay(dict(zip(kinds, parts)), smoothstep((up_to - above) / 0.25 + 0.5))
        silt = _between(-above + 1.3 * noise("silt", 19.0, 3), SILT)
        for kind, part in zip(kinds.values(), parts):
            lies[self.beds.index(kind["bed"])] += part * (1.0 - silt)
        lies[self.beds.index("mud_bed")] += silt
        lies *= above < beds.HIGHER * beds.FARTHEST
        return beds.across_level(above, 0.0)

    def _lay_banks(self, lay, noise, grid, height, there, shares, edge, width, level, bend, much, spring, parts):
        """What lies beside a river or a brook: bars at the inner side of its bends, bare earth at the outer side,
        rock where the land is steep, and in places nothing, so that the turf goes down to the water."""
        reach = np.minimum(BANK[0] + BANK[1] * width, BANK[2])
        above = height - level
        desert = shares.get("desert", 0.0)
        inner, outer = np.maximum(bend, 0.0), np.maximum(-bend, 0.0)
        for name, bank in self.water["banks"].items():
            fits = sum(bank["beside"].get(bed, 0.0) * part for bed, part in zip(self.beds, parts))
            uneven = sum(strong * noise(f"bank_{name}_{i}", long, octaves) for i, (long, octaves, strong) in enumerate(UNEVEN_BANK))
            wide = reach * (fits - SELDOM + uneven + bank["inside"] * inner + bank["outside"] * outer)
            share = smoothstep((wide - edge) / (0.5 * reach) + 0.3) * (wide > 0.0) * smoothstep((bank["above"] - above) / 0.4 + 0.5)
            lay(name, 0.92 * share * much * (1.0 - 0.8 * desert))
        rocky = _between(self.causes.steep.at(grid, 1) + 0.25 * noise("rocky_bank", 12.0, 3), ROCKY)
        lay("rock", 0.9 * rocky * much * smoothstep((1.6 * reach - edge) / reach))
        lay("gravel_bar", 0.9 * smoothstep(2.0 * spring) * smoothstep((1.3 + 0.8 * noise("spring", 3.0, 2) - edge) / 0.8))

    def look(self, grid, there, wets):
        """What the shader is told: Name of an effect -> how much, from -1 to 1. [wets] is how much a brook wets it."""
        x, z = grid.places()
        found = {name: causes.sum_of(there, self.settings, name) for name in causes.EFFECTS}
        for biome, layer in self.shares.items():
            for name in causes.EFFECTS:
                much = self.settings["biomes"][biome].get(name, 0.0)
                if much:
                    found[name] = found[name] + much * self._coarse_at(layer, x, z)
        found["damp"] = found["damp"] + (np.maximum(found["damp"], 1.0) - found["damp"]) * wets
        return {name: np.clip(much, -1.0, 1.0) for name, much in found.items()}

    def paint(self, grid, height):
        """(the control map, in Terrain3D's 32 bits; the colour map, RGBA of 8
        bits) of [grid]; [height] has [margin] metres more on every side."""
        there = self.causes_at(grid, height)
        more = round(self.margin / grid.pixel) - 1
        height = height[more:-more, more:-more]
        slope = np.degrees(np.arctan(np.hypot(height[1:-1, 2:] - height[1:-1, :-2], height[2:, 1:-1] - height[:-2, 1:-1]) / (2 * grid.pixel)))
        height = height[1:-1, 1:-1]
        land, lies, wets, across, by_brook, desert = self.weights(grid, height, slope, there)
        land[[NUMBER[name] for name in self.beds]] = 0.0
        snow = land[NUMBER["snow"]]
        order, shares = _two_heaviest(land)
        # Where its edge comes by, one bed and one ground of the land, as much of each: the shader finds the edge
        # itself. Where all is under water, two beds.
        beds_order, beds_shares = _two_heaviest(lies)
        beds_order = np.array([NUMBER[name] for name in self.beds])[beds_order]
        wet = lies.sum(axis=0) > 0.5
        by_edge = wet & (by_brook | (np.abs(across) < EDGE_SHOWS))
        under = wet & (across < UNDER_WATER) & ~by_brook
        order = np.where(under, beds_order, np.where(by_edge, np.stack([order[0], beds_order[0]]), order))
        first, second = np.where(under, beds_shares, np.where(by_edge, 0.5, shares))
        # So it is with a road, too. At the water it ends where the bed begins.
        by_road, road = self._road_at(grid)
        x, z = grid.places()
        road = _dry_road(road, desert + DESERT_RAGGED * fractal(x, z, self.seed, "desert_road", 9.0, 2))
        on = (road >= 0) & ~under
        order = np.where(on, np.stack([np.where(by_edge & (np.abs(by_road) < 1.2), order[1], order[0]), road]), order)
        first, second = np.where(on, 0.5, first), np.where(on, 0.5, second)
        blend = np.rint(255.0 * second / (first + second)).astype(np.uint32)
        base = order[0].astype(np.uint32)
        overlay = np.where(blend > 0, order[1], order[0]).astype(np.uint32)
        look = self.look(grid, there, wets)
        for share, lies_there in [(self._beaten(x, z), BEATEN_LOOK), *((share, FIELDS_LOOK[name]) for name, share in self._farmed(grid))]:
            for name, much in lies_there.items():
                look[name] = (look[name] + share * (much - look[name])).astype(look[name].dtype)
        # On a path in the mountains the loose stuff is the snow that lies there: it covers the path as much.
        look["loose"] = np.where(on & (road == NUMBER["mountain_path"]), snow, look["loose"]).astype(look["loose"].dtype)
        # In the bits in which Terrain3D has the turn and the size of a texture, which our shader
        # doesn't use: two numbers from -15 to 15, so that 0 is a place without any cause.
        loose, stones = (np.rint(15.0 * look[name]).astype(np.int32).astype(np.uint32) & np.uint32(31) for name in ("loose", "stones"))
        control = base << 27 | overlay << 22 | blend << 14 | loose << 9 | stones << 4
        shade = 0.88 + 0.12 * fractal(x, z, self.seed, "shade", 260.0, 5)
        # Only the green is a colour. The red says how far a road is, and the blue how far the water is.
        # The alpha is how damp the ground is, in as many steps: a half is as it is.
        colour = np.stack([0.5 + 0.5 * by_road / NO_ROAD, shade, beds.as_colour(across), 0.5 + 0.5 * np.rint(15.0 * look["damp"]) / 15.0], axis=-1)
        return control, np.rint(np.clip(colour, 0.0, 1.0) * 255.0).astype(np.uint8)


_between = causes.between


def _at_the_edge(found, thinned, wooded):
    """Where a wood is [thinned] out, what its ground is without the leaves that lie in it, and where it is [wooded] outside, those leaves; in [found], how strong each ground is."""
    leaves = NUMBER["leaf_wood"]
    total = found.sum(axis=0)
    found /= np.where(total > 0.0, total, 1.0)
    open_land = found.copy()
    open_land[leaves] = 0.0
    open_land[NUMBER["earth"]] *= LESS_EARTH
    open_land[NUMBER["grassland"]] += 1e-12
    open_land /= open_land.sum(axis=0)
    found += thinned * (open_land - found)
    found *= 1.0 - wooded
    found[leaves] += wooded


def _dry_road(road, desert):
    """[road], the number of the ground of the road at each place, or -1; of dry sand where there is so much [desert]."""
    for name, dry in IN_DESERT.items():
        road = np.where((road == NUMBER[name]) & (desert > DESERT_FROM), NUMBER[dry], road)
    return road


def _two_heaviest(weights):
    """(which two of [weights] are the heaviest, and how heavy they are)."""
    order = np.argsort(-weights, axis=0, kind="stable")[:2]
    return order, np.take_along_axis(weights, order, axis=0)


def region_grid(x, z, size, pixel):
    """The places of a region of Terrain3D: [size] each way, the first at its
    north-west corner."""
    return grids.Grid(x * size * pixel, z * size * pixel, pixel, size)

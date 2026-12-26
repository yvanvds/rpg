"""Which ground lies where in the game (build_regions.py): from
the biomes of the coarse map, how steep the ground is, how high, and the water.
It needs scipy and numba.

The land decides (#306): causes.py says how wet a place is, whether it is a hollow or a
ridge and so on, and data/world/ground_causes.json which grounds that favours. Those of the
biomes round a place compete, with noise that only breaks up their edges, and the strongest
lies there. Over that come sand on shores, bare earth on slopes, scree on those of the mountains
and at the foot of cliffs, rock where it is steep or high, snow above that, and stones in the
rivers. The two heaviest are painted, as Terrain3D does it: a base, an overlay, and how much of
the overlay shows. A colour laid over all of it varies the shade. What a ground looks like is not
known here: it is a family of textures, mixed by data/world/ground_mix.json. The ground's shader
is told how damp a place is, how much loose soil and leaves gathered there, and how many stones, so
that it mixes by the same causes.

What is painted at a place depends on that place only, never on the region.
"""

import json
import os

import numpy as np
from scipy import ndimage

import causes
import courses
import grids
import ribbons
import runoff
import streams
import tiles
import waters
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
BEACH = 2.5  # metres above the sea or a lake that are sand
MARSH_BEACH = 0.45  # and above the sea in a marsh, which would be all sand
LAKE_NEAR = 5  # pixels of the coarse map round a lake that can be its shore
# Metres of earth beside a river: so many, and so many more for each metre that it is wide,
# up to the last.
RIVER_BANK = (1.6, 0.25, 6.0)
# How far a river's stones go on beside its water, in metres: along one that falls less than
# the first tangent they lie only in it, along one that falls more than the second so far.
STONY, STONES = (0.02, 0.09), (-0.6, 1.8)
# A brook has some beside it too: BROOK of the way to the last, up to the first of these
# widths, and none more at the second. Its bed is so narrow that it would have none in it.
BROOK, BROOKS = 0.5, (4.0, 9.0)
NARROWEST = 3.4  # metres: what the 2 m grid makes of a smaller stream (waters.py)
# A large river has bars (#304): sand, and mud in a marsh, from so many metres below its water to so many
# above it, where the ground is no steeper than from the third to the fourth number, in degrees.
BARS = (1.7, 0.45, 5.0, 9.0)
# A brook (#291): how much of its bed is stones on level ground, and the tangent from which on it is all stones; how
# many metres of earth lie beside it, on average.
BROOK_STONES, BROOK_BANK = (0.72, 0.05), 1.3
RILL_STONES, RILL_EARTH = 0.85, 0.75  # and of a rill, where it is nearly a brook
MOUTH = (0.1, 2.0)  # metres above the sea: a river as low as the first has a bed of sand, and only above the second of stones


class Drained(tiles.Tiles):
    """How much water runs through each place, in files as those of the heights."""

    def height_path(self, name):
        return os.path.join(self.folder, f"drained_{name}.npy")


def _brook_fall(line):
    """The tangent by which a brook falls about each of its points."""
    return ndimage.gaussian_filter1d(-np.gradient(line[:, streams.LEVEL], streams.STEP), 4.0 / streams.STEP)


class Painter:
    def __init__(self, folder):
        """Of the world that is built in [folder]."""
        with open(os.path.join(folder, "map.json"), encoding="utf-8") as f:
            facts = json.load(f)
        with open(os.path.join(folder, "ground", "water.json"), encoding="utf-8") as f:
            water = json.load(f)
        self.size, self.pixel, self.seed, self.sea_level = facts["size"], facts["pixel"], facts["seed"], facts["sea_level"]
        self.rock_above, self.snow_above = facts["rock_above"], facts["snow_above"]
        biome = np.load(os.path.join(folder, "biome.npy"))
        self.biomes = facts["biomes"]
        self.settings = causes.read_settings(GROUNDS)
        # The share of each biome in the land round a place, as if the sea and the lakes were land too.
        shares = {name: biome == number for number, name in enumerate(self.biomes) if name in self.settings["biomes"]}
        missing = set(self.biomes) - set(shares) - {"sea", "lake"}
        if missing:
            raise ValueError(f"data/world/ground_causes.json has no biome {', '.join(sorted(missing))}")
        spread = {name: ndimage.gaussian_filter(share.astype(np.float64), SPREAD / self.pixel) for name, share in shares.items()}
        land = sum(spread.values()) + 1e-9
        self.shares = {name: (share / land).astype(np.float32) for name, share in spread.items() if shares[name].any()}
        self.marsh = shares["marsh"].astype(np.float32) if "marsh" in shares else np.zeros(biome.shape, np.float32)
        self.causes = causes.Causes(folder, self.settings, self.rock_above, self._wood)
        self.margin = self.causes.margin
        columns = [water["river_columns"].index(name) for name in courses.COLUMNS]
        self.rivers = []
        arms = {river["id"] for river in facts["rivers"] if river["arm_of"]}
        for river in water["rivers"]:
            line = np.array(river["points"], np.float64)[:, columns]
            stony = np.maximum(_between(courses.fall_of(line), STONY), BROOK * (1.0 - _between(line[:, courses.WIDTH], BROOKS)))
            stones = STONES[0] + (STONES[1] - STONES[0]) * stony
            self.rivers.append(np.column_stack([line[:, [courses.X, courses.Z, courses.WIDTH, courses.LEVEL]], stones,
                                                waters.how_large(line, river["id"] in arms)]))
        self.brooks = [np.column_stack([line[:, [streams.X, streams.Z, streams.WIDTH]], _brook_fall(line), line[:, streams.LEVEL]])
                       for _, _, line in ribbons.read(os.path.join(folder, "ground"), water)]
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

    def _coarse_at(self, layer, x, z, order=1):
        at = [(v + self.size / 2) / self.pixel - 0.5 for v in (z, x)]
        return ndimage.map_coordinates(layer, at, output=np.float32, order=order, mode="nearest")

    def _wood(self, grid):
        return self._coarse_at(self.shares["forest"], *grid.places()) if "forest" in self.shares else np.zeros(grid.shape, np.float32)

    def _to_river(self, grid):
        """(Metres to the edge of the nearest river's water, below 0 in it and infinity when it
        is far; how wide its banks are there; the level of its water; how far from it lie stones; and
        how much it is a large one)."""
        found, bank = np.full(grid.shape, np.inf), np.ones(grid.shape)
        level, stones, large = np.zeros(grid.shape), np.zeros(grid.shape), np.zeros(grid.shape)
        for line in self.rivers:
            reach = float(line[:, 2].max() / 2 + 3 * RIVER_BANK[2])
            if runoff.is_near(line, grid.x0, grid.z0, grid.pixel, grid.count, reach):
                away, values = runoff.along_line(line, float(grid.x0), float(grid.z0), float(grid.pixel), grid.count, reach)
                width = np.maximum(values[..., 0], NARROWEST)
                away = away - width / 2
                level, stones, large = (np.where(away < found, values[..., i], before) for i, before in ((1, level), (2, stones), (3, large)))
                bank = np.where(away < found, np.minimum(RIVER_BANK[0] + RIVER_BANK[1] * width, RIVER_BANK[2]), bank)
                found = np.minimum(found, away)
        return found, bank, level, stones, large

    def _brooks_at(self, grid):
        """(Metres to the edge of the bed of the nearest brook, below 0 in it and infinity when it is far; and its fall),
        and how much each place is a rill, 0 to 1."""
        found, fall = np.full(grid.shape, np.inf), np.zeros(grid.shape)
        for line in self.brooks:
            reach = float(line[:, 2].max() / 2 + 8.0)
            if runoff.is_near(line, grid.x0, grid.z0, grid.pixel, grid.count, reach):
                away, values = runoff.along_line(line, float(grid.x0), float(grid.z0), float(grid.pixel), grid.count, reach)
                away = away - np.maximum(values[..., 0] / 2, waters.NARROW * grid.pixel)
                fall = np.where(away < found, values[..., 1], fall)
                found = np.minimum(found, away)
        # With what lies round it, for a rill is wider than the one line of pixels in which it runs.
        drained = np.nan_to_num(self.drained.read(grids.Grid(grid.x0 - grid.pixel, grid.z0 - grid.pixel, grid.pixel, grid.count + 2)))
        rill = np.where(drained > self.rill, 0.55 + 0.45 * smoothstep((drained - self.rill) / (self.brook - self.rill)), 0.0)
        rill = np.maximum(rill, 0.55 * ndimage.maximum_filter(rill, 3))[1:-1, 1:-1]
        return found, fall, np.where(found > 0, rill, 0.0)

    def _compete(self, x, z, there, noise, height):
        """The weight of each ground of the biomes round a place, together 1."""
        found, strength = np.zeros((len(GROUNDS), *x.shape), np.float32), {}

        def lay(name, share, more):
            if name not in strength:
                strength[name] = (sum(strong * noise(f"compete_{name}_{i}", long, octaves) for i, (long, octaves, strong) in enumerate(COMPETE))
                                  + causes.sum_of(there, self.settings, name))
            found[NUMBER[name]] += np.exp(SHARP * (share + strength[name] + more))

        for biome, layer in self.shares.items():
            share = self._coarse_at(layer, x, z)
            if share.max() <= NOWHERE:
                continue
            share = np.where(share > NOWHERE, np.log(np.maximum(share, NOWHERE)), -np.inf)
            lay(self.settings["biomes"][biome]["cover"], share, 0.0)
            for name, less in self.settings["biomes"][biome].get("patches", {}).items():
                lay(name, share, less)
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
        in degrees, and [there] is what causes.py says of it; and how much a brook or a rill wets it, 0 to 1)."""
        x, z = grid.places()

        def noise(channel, wavelength, octaves):
            return fractal(x, z, self.seed, channel, wavelength, octaves)

        found = self._compete(x, z, there, noise, height)

        def lay(name, share):
            """[name] over what is there, on this share of the ground."""
            nonlocal found
            found = found * (1.0 - share)
            found[NUMBER[name]] += share

        rough = ROUGH * noise("crags", 24.0, 3)
        beach = BEACH + 1.6 * noise("beach", 40.0, 2)
        marsh = self._coarse_at(self.marsh, x, z)
        top = beach + 1.0 + (MARSH_BEACH * (0.6 + 0.4 * beach / BEACH) - beach - 1.0) * marsh
        lay("beach", smoothstep((self.sea_level + top - height) / (1.6 - 1.2 * marsh)))
        lay("beach", smoothstep((self._coarse_at(self.lake_level, x, z, 0) + 0.4 * beach + 0.5 - height) / 0.5))
        sandy = found[[NUMBER[name] for name in ("beach", "desert", "desert_pan")]].sum(axis=0)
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
        # The brooks and the rills. Snow lies over the smallest.
        to_brook, falls, rills = self._brooks_at(grid)
        dry = np.float32(1.0) - found[NUMBER["snow"]] * 0.6
        rills = rills * dry * smoothstep(0.9 + 0.9 * noise("bare", 38.0, 4))
        lay("earth", RILL_EARTH * rills * (1.0 - sandy))
        lay("river_stones", RILL_STONES * rills * (0.65 + 0.35 * _between(slope, (4.0, 16.0))))
        ragged_bank = np.maximum(BROOK_BANK * (1.0 + 1.6 * noise("brook_bank", 9.0, 3)), 0.2)
        lay("earth", 0.85 * smoothstep((ragged_bank - to_brook) / ragged_bank + 0.2) * (1.0 - 0.7 * sandy) * (to_brook < 7.0))
        stones = BROOK_STONES[0] + (1.0 - BROOK_STONES[0]) * smoothstep(falls / BROOK_STONES[1])
        lay("river_stones", stones * smoothstep((0.7 + 0.5 * ragged_bank * _between(falls, (0.03, 0.2)) - to_brook) / 0.7))
        wets = np.maximum(smoothstep((1.6 - to_brook) / 1.6), 0.7 * rills)
        # The sea bed has no river in it, and the stones end in the sand of the mouth.
        away, bank, level, stones, large = self._to_river(grid)
        away = away + 0.06 * bank * rough
        bare = smoothstep((level + 0.03 * rough - self.sea_level - MOUTH[0]) / (MOUTH[1] - MOUTH[0]))
        lay("earth", 0.8 * bare * smoothstep((1.4 * bank - away) / bank))
        lay("river_stones", bare * smoothstep(stones - away))
        if large.any():
            above = height - level + 0.03 * rough
            bars = large * smoothstep((BARS[1] - above) / 0.3) * smoothstep((above + BARS[0]) / 0.7) * (1.0 - _between(slope + 0.3 * rough, BARS[2:]))
            bars *= smoothstep((3.0 * bank - away) / bank) * (level > self.sea_level + MOUTH[0])
            lay("beach", bars * (1.0 - marsh))
            lay("earth", bars * marsh)
        return found, wets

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
        there = self.causes.at(grid, height)
        more = round(self.margin / grid.pixel) - 1
        height = height[more:-more, more:-more]
        slope = np.degrees(np.arctan(np.hypot(height[1:-1, 2:] - height[1:-1, :-2], height[2:, 1:-1] - height[:-2, 1:-1]) / (2 * grid.pixel)))
        weights, wets = self.weights(grid, height[1:-1, 1:-1], slope, there)
        order = np.argsort(-weights, axis=0, kind="stable")[:2]
        first, second = np.take_along_axis(weights, order, axis=0)
        blend = np.rint(255.0 * second / (first + second)).astype(np.uint32)
        base = order[0].astype(np.uint32)
        overlay = np.where(blend > 0, order[1], order[0]).astype(np.uint32)
        look = self.look(grid, there, wets)
        # In the bits in which Terrain3D has the turn and the size of a texture, which our shader
        # doesn't use: two numbers from -15 to 15, so that 0 is a place without any cause.
        loose, stones = (np.rint(15.0 * look[name]).astype(np.int32).astype(np.uint32) & np.uint32(31) for name in ("loose", "stones"))
        control = base << 27 | overlay << 22 | blend << 14 | loose << 9 | stones << 4
        x, z = grid.places()
        shade = 0.88 + 0.12 * fractal(x, z, self.seed, "shade", 260.0, 5)
        warmth = 0.07 * fractal(x, z, self.seed, "warmth", 600.0, 3)
        # The alpha is how damp the ground is, in as many steps: a half is as it is.
        colour = np.stack([shade + warmth, shade, shade - warmth, 0.5 + 0.5 * np.rint(15.0 * look["damp"]) / 15.0], axis=-1)
        return control, np.rint(np.clip(colour, 0.0, 1.0) * 255.0).astype(np.uint8)


_between = causes.between


def region_grid(x, z, size, pixel):
    """The places of a region of Terrain3D: [size] each way, the first at its
    north-west corner."""
    return grids.Grid(x * size * pixel, z * size * pixel, pixel, size)

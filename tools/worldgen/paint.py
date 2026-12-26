"""Which ground lies where in the game (build_regions.py): from
the biomes of the coarse map, how steep the ground is, how high, and the water.
It needs scipy and numba.

Each place gets the weight of every ground: first what lies in its biome, and
then, over that, sand on shores, bare earth on slopes, scree on those of the mountains,
rock where it is steep or high, snow above that, and stones in the rivers. The two
heaviest are painted, as Terrain3D
does it: a base, an overlay, and how much of the overlay shows. A colour laid
over all of it varies the shade. What a ground looks like is not known here: it is
a family of textures, mixed by data/world/ground_mix.json.

What is painted at a place depends on that place only, never on the region.
"""

import json
import os

import numpy as np
from scipy import ndimage

import courses
import grids
import runoff
import waters
from noise import fractal, smoothstep

# The grounds, by number: their order in the file that says how each of them is mixed.
MIX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "world", "ground_mix.json")
with open(MIX, encoding="utf-8") as _mix:
    GROUNDS = list(json.load(_mix)["painted"])
NUMBER = {name: i for i, name in enumerate(GROUNDS)}

# What lies in each biome on level ground. Rock and snow are bare because of their
# height; where that ends, on the detailed ground, heath goes on.
COVER = {"sea": "beach", "lake": "beach", "grassland": "grassland", "plains": "plains", "heath": "heath",
         "forest": "leaf_wood", "desert": "desert", "rock": "heath", "snow": "heath",
         "marsh": "grassland"}
# Patches of something else in it: (ground, its weight at most against the 1 of
# the cover, above which noise, -1 to 1, on which channel).
PATCHES = {
    "grassland": [("plains", 0.85, 0.12, "patches"), ("earth", 0.8, 0.34, "bare")],
    "plains": [("grassland", 0.9, 0.10, "patches"), ("earth", 0.8, 0.30, "bare")],
    "heath": [("earth", 0.95, 0.14, "bare"), ("grassland", 0.8, 0.22, "patches")],
    "forest": [("grassland", 0.8, 0.22, "patches"), ("earth", 0.8, 0.26, "bare")],
    "desert": [("desert_pan", 2.0, 0.08, "patches")],
    "marsh": [("earth", 0.9, 0.16, "bare")],
}
PATCH_EDGE = 0.25  # of the noise, over which a patch sets in
# Firs take over from leaf trees where it is cold: from where, and up to where, in metres of
# height. Each metre to the north counts as so much height, and noise moves it by so much.
FIRS, NORTH, FIRS_RAGGED = (265.0, 305.0), 0.05, 45.0

RAGGED = 26.0  # metres by which the borders of the biomes are frayed
BARE = (25.0, 33.0)  # degrees: from where, and up to where, earth or scree shows on a slope
STEEP = (34.0, 42.0)  # and rock
SCREE = (-190.0, -90.0)  # metres from the rock line: from where, and up to where, the bare slopes are scree
SNOW_SLIDES = (44.0, 54.0)  # and snow does not stay
ROUGH = 6.0  # degrees by which noise moves those borders
SNOW_LINE = 60.0  # metres by which it moves the rock and the snow line, as terrain.py does
LINE_EDGE = 50.0  # metres of height over which either sets in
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
MOUTH = (0.1, 2.0)  # metres above the sea: a river as low as the first has a bed of sand, and only above the second of stones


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
        self.shares = [(biome == number).astype(np.float32) for number in range(len(self.biomes))]
        columns = [water["river_columns"].index(name) for name in courses.COLUMNS]
        self.rivers = []
        arms = {river["id"] for river in facts["rivers"] if river["arm_of"]}
        for river in water["rivers"]:
            line = np.array(river["points"], np.float64)[:, columns]
            stony = np.maximum(_between(courses.fall_of(line), STONY), BROOK * (1.0 - _between(line[:, courses.WIDTH], BROOKS)))
            stones = STONES[0] + (STONES[1] - STONES[0]) * stony
            self.rivers.append(np.column_stack([line[:, [courses.X, courses.Z, courses.WIDTH, courses.LEVEL]], stones,
                                                waters.how_large(line, river["id"] in arms)]))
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

    def weights(self, grid, height, slope):
        """The weight of each of GROUNDS at each place of [grid], where the
        ground has this [height] and [slope], in degrees."""
        x, z = grid.places()

        def noise(channel, wavelength, octaves):
            return fractal(x, z, self.seed, channel, wavelength, octaves)

        found = np.zeros((len(GROUNDS), *grid.shape), np.float32)

        def lay(name, share):
            """[name] over what is there, on this share of the ground."""
            nonlocal found
            found = found * (1.0 - share)
            found[NUMBER[name]] += share

        spots = {"patches": noise("patches", 110.0, 4), "bare": noise("bare", 38.0, 4)}
        bent_x, bent_z = x + RAGGED * noise("ragged_x", 70.0, 4), z + RAGGED * noise("ragged_z", 70.0, 4)
        firs = _between(height - NORTH * z + FIRS_RAGGED * noise("firs", 260.0, 4), FIRS)
        for biome, share in zip(self.biomes, self.shares):
            share = self._coarse_at(share, bent_x, bent_z)
            if not share.any():
                continue
            if biome == "forest":
                found[NUMBER["fir_wood"]] += share * firs
                found[NUMBER[COVER[biome]]] += share * (1.0 - firs)
            else:
                found[NUMBER[COVER[biome]]] += share
            for name, most, above, channel in PATCHES.get(biome, []):
                found[NUMBER[name]] += share * most * smoothstep((spots[channel] - above) / PATCH_EDGE)
        found /= found.sum(axis=0)

        rough = ROUGH * noise("crags", 24.0, 3)
        beach = BEACH + 1.6 * noise("beach", 40.0, 2)
        marsh = self._coarse_at(self.shares[self.biomes.index("marsh")], x, z) if "marsh" in self.biomes else 0.0
        top = beach + 1.0 + (MARSH_BEACH * (0.6 + 0.4 * beach / BEACH) - beach - 1.0) * marsh
        lay("beach", smoothstep((self.sea_level + top - height) / (1.6 - 1.2 * marsh)))
        lay("beach", smoothstep((self._coarse_at(self.lake_level, x, z, 0) + 0.4 * beach + 0.5 - height) / 0.5))
        sandy = found[[NUMBER[name] for name in ("beach", "desert", "desert_pan")]].sum(axis=0)
        # The rock and the snow line, higher on level ground.
        ragged = height + SNOW_LINE * noise("snow_line", 500.0, 4)
        open_slope, high = _between(slope + rough, BARE) * (1.0 - sandy), _between(ragged - self.rock_above, SCREE)
        lay("earth", 0.75 * open_slope * (1.0 - high))
        lay("scree", open_slope * high)
        lay("rock", smoothstep((ragged + 2.0 * np.clip(slope - 25.0, -25.0, 25.0) - self.rock_above) / LINE_EDGE + 0.5))
        lay("rock", _between(slope + rough, STEEP))
        lay("snow", smoothstep((ragged - self.snow_above) / LINE_EDGE + 0.5) * (1.0 - _between(slope + rough, SNOW_SLIDES)))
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
        return found

    def paint(self, grid, height):
        """(the control map, in Terrain3D's 32 bits; the colour map, RGBA of 8
        bits) of [grid]; [height] has a place more on every side."""
        slope = np.degrees(np.arctan(np.hypot(height[1:-1, 2:] - height[1:-1, :-2], height[2:, 1:-1] - height[:-2, 1:-1]) / (2 * grid.pixel)))
        weights = self.weights(grid, height[1:-1, 1:-1], slope)
        order = np.argsort(-weights, axis=0, kind="stable")[:2]
        first, second = np.take_along_axis(weights, order, axis=0)
        blend = np.rint(255.0 * second / (first + second)).astype(np.uint32)
        base = order[0].astype(np.uint32)
        overlay = np.where(blend > 0, order[1], order[0]).astype(np.uint32)
        control = base << 27 | overlay << 22 | blend << 14
        x, z = grid.places()
        shade = 0.88 + 0.12 * fractal(x, z, self.seed, "shade", 260.0, 5)
        warmth = 0.07 * fractal(x, z, self.seed, "warmth", 600.0, 3)
        # The alpha is how much rougher or smoother the ground is: a half is as it is.
        colour = np.stack([shade + warmth, shade, shade - warmth, np.full_like(shade, 0.5)], axis=-1)
        return control, np.rint(np.clip(colour, 0.0, 1.0) * 255.0).astype(np.uint8)


def _between(slope, limits):
    return smoothstep((slope - limits[0]) / (limits[1] - limits[0]))


def region_grid(x, z, size, pixel):
    """The places of a region of Terrain3D: [size] each way, the first at its
    north-west corner."""
    return grids.Grid(x * size * pixel, z * size * pixel, pixel, size)

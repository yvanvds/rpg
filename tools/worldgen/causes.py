"""What the land is like at each place, which decides which ground lies there (#306;
docs/design/world-building.md, "The land decides"): how wet it is, whether it is a hollow or a
ridge, whether it lies at the foot of a cliff, which way it faces, how high it lies and how deep
in a wood. paint.py paints by them, and preview_causes.py draws them.

Each cause is a layer from 0 to 1. How it is measured and what it does is in
data/world/ground_causes.json, all of one cause together. There is no noise in them.

A cause at a place depends on the land round that place only, not on the grid it is asked for.
"""

import json
import os

import numpy as np
from scipy import ndimage

import grids
import tiles
from noise import smoothstep

SETTINGS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "world", "ground_causes.json")
# What a cause can do, beside to favour a ground: these numbers go to the ground's shader; and those of the lines are
# metres by which it lowers them, but for "steep", which is by how many degrees a slope has to be steeper to be rock.
EFFECTS, LINES = ("damp", "loose", "stones"), ("rock", "snow", "firs", "steep")
NAMES = ("wet", "hollow", "ridge", "cliff_foot", "fallen_stones", "north", "south", "high", "deep_wood", "edge_of_wood")
_OF_THEIR_OWN = {"hollow": {"near", "round"}, "cliff_foot": {"angle", "reach"}, "fallen_stones": {"angle"}}

WIDE_PIXEL = 8.0  # metres: of the layers of the whole world
SOAKS = 3.0  # metres that water soaks into the land beside it, or a wet place would end in the straight sides of a pixel
FACES_OVER = 5.0  # metres over which the ground is smoothed to see which way it faces
WAYS, STEPS = 16, 9  # how many ways, and how far apart, one looks up for a cliff
CUT = 3.0  # a blur ends after so many times its size


class SettingsError(ValueError):
    pass


def read_settings(grounds, path=SETTINGS):
    """The settings; [grounds] are the names that can be painted."""
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    if set(settings) != {"causes", "biomes"}:
        raise SettingsError(f"{path} must have \"causes\" and \"biomes\"")
    if set(settings["causes"]) != set(NAMES):
        raise SettingsError(f"\"causes\" must have {', '.join(NAMES)}, each once")
    for name, cause in settings["causes"].items():
        unknown = set(cause) - {"from", "favours", *EFFECTS, *LINES} - _OF_THEIR_OWN.get(name, set())
        unknown |= set(cause.get("favours", {})) - set(grounds)
        if unknown:
            raise SettingsError(f"the cause {name} has an unknown {', '.join(sorted(unknown))}")
    for name, biome in settings["biomes"].items():
        unknown = set(biome) - {"cover", "patches", *EFFECTS}
        unknown |= ({biome["cover"]} | set(biome.get("patches", {}))) - set(grounds)
        if unknown:
            raise SettingsError(f"the biome {name} has an unknown {', '.join(sorted(unknown))}")
    return settings


class Wetness(tiles.Tiles):
    """How wet each place is, 0 to 255, in files as those of the heights."""

    def height_path(self, name):
        return os.path.join(self.folder, f"wetness_{name}.npy")


def between(value, limits):
    """0 at the first of [limits], 1 at the last, and smooth between; the last may be the lower one."""
    return smoothstep((value - limits[0]) / (limits[1] - limits[0]))


def sum_of(causes, settings, effect):
    """What all [causes] together do: an effect, a line, or how much they favour a ground."""
    total = 0.0
    for name, layer in causes.items():
        cause = settings["causes"][name]
        much = cause.get(effect, cause.get("favours", {}).get(effect, 0.0))
        if much:
            total = total + much * layer
    return total


class Causes:
    def __init__(self, folder, settings, rock_above, wood):
        """Of the world that is built in [folder]. [wood](grid) says how much of the land round each place is wood, 0 to 1."""
        self.settings, self.rock_above, self.wood = settings, rock_above, wood
        self.wetness = Wetness.built(os.path.join(folder, "ground"))[0]
        ground = tiles.Tiles.built(os.path.join(folder, "ground"))[0]
        whole = grids.Grid(-ground.size / 2, -ground.size / 2, WIDE_PIXEL, round(ground.size / WIDE_PIXEL) + 1)
        height = ground.read(whole)
        missing = np.isnan(height)
        round_about = settings["causes"]["hollow"]["round"][0]
        self.mean = grids.Layer(whole, _blurred(np.where(missing, 0.0, height), round_about / WIDE_PIXEL))
        self.steep = grids.Layer(whole, np.hypot(*np.gradient(self.mean.values, WIDE_PIXEL)))
        cliff = settings["causes"]["cliff_foot"]
        # Metres round a place that at() has to know the heights of.
        self.margin = ground.pixel * int(np.ceil(max(cliff["reach"], CUT * settings["causes"]["hollow"]["near"][0]) / ground.pixel + 1))

    def at(self, grid, height):
        """Name -> how much there is of it at each place of [grid]; [height] goes on [margin] metres on every side."""
        settings, pixel = self.settings["causes"], grid.pixel
        more = round(self.margin / pixel)
        inside = np.s_[more:-more, more:-more]
        height = height.astype(np.float64)
        here = height[inside]

        def much(name, value):
            return between(value, settings[name]["from"]).astype(np.float32)

        # How far a place lies below the ground near it and that farther round it, against how
        # uneven such ground is anyway: on a mountain a hollow has to be deeper.
        size, level, steep, weight = settings["hollow"]["near"]
        near, slopes = _blurred(height, size / pixel)[inside], self.steep.at(grid, 1)
        low = weight * (near - here) / (level + steep * slopes)
        _, level, steep, weight = settings["hollow"]["round"]
        low = low + weight * (self.mean.at(grid, 1) - near) / (level + steep * slopes)

        south, east = np.gradient(_blurred(height, FACES_OVER / pixel), pixel)
        # From -1, a steep slope to the south, to 1, one to the north.
        north = (south / np.sqrt(south * south + east * east + 0.15 ** 2))[inside]
        beside = int(np.ceil(CUT * SOAKS / pixel)) + 1
        wet = np.nan_to_num(self.wetness.read(grid.grown(beside * pixel))) / 255.0
        wet = _blurred(wet, SOAKS / pixel)[beside:-beside, beside:-beside]
        wood = self.wood(grid)
        return {
            "wet": much("wet", wet),
            "hollow": much("hollow", low), "ridge": much("ridge", -low),
            **{name: much(name, value) for name, value in self._below_cliffs(height, more, pixel).items()},
            "north": much("north", north), "south": much("south", -north),
            "high": much("high", here / self.rock_above),
            "deep_wood": much("deep_wood", wood),
            "edge_of_wood": much("edge_of_wood", wood) * smoothstep(wood / 0.3),
        }

    def _below_cliffs(self, height, more, pixel):
        """How many metres above each place the loose stones would lie that come down from what is
        higher round it, if they stay lying at the angle of that cause: so of a slope less steep nothing comes."""
        reach = self.settings["causes"]["cliff_foot"]["reach"]
        rests = {name: np.tan(np.radians(self.settings["causes"][name]["angle"])) for name in ("cliff_foot", "fallen_stones")}
        count = height.shape[0] - 2 * more
        here = height[more:more + count, more:more + count]
        found = {name: np.full(here.shape, -np.inf) for name in rests}
        for way in range(WAYS):
            east, south = np.cos(2 * np.pi * way / WAYS), np.sin(2 * np.pi * way / WAYS)
            for step in range(1, STEPS + 1):
                away = reach * (step / STEPS) ** 1.5 / pixel
                dz, dx = round(south * away), round(east * away)
                if not (dz or dx):
                    continue
                above = height[more + dz:more + dz + count, more + dx:more + dx + count] - here
                for name, rest in rests.items():
                    np.maximum(found[name], above - pixel * np.hypot(dx, dz) * rest, out=found[name])
        return found


def _blurred(values, size):
    return ndimage.gaussian_filter(np.asarray(values, np.float64), size, truncate=CUT, mode="nearest")

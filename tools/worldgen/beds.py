"""What lies in the water and beside it (#307; docs/design/world-building.md, "Beds, banks and coasts"):
the bed of a river, its banks, the shore of a lake and the coast of the sea, each by the water and by the land
round it. paint.py paints by them.

Everything of it that can be chosen is in data/world/beds_and_banks.json. Each kind of ground there gets a score at a
place: of how steeply the water falls, how wide it is, how steep the land is and which biome it is. Noise moves
the scores a little, and the kinds share the place by them, the more the higher they are. So a river changes
its bed little by little as it goes from the mountains to the sea, and in patches.
"""

import json
import os

import numpy as np
from scipy import ndimage

import streams
from noise import smoothstep

SETTINGS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "world", "beds_and_banks.json")
_CURVES = {"fall", "width", "steep"}
_KEYS = {"beds": {"base", "land", "fall", "width"}, "banks": {"beside", "inside", "outside", "above"},
         "lakes": {"base", "land", "steep", "bed"}, "coasts": {"base", "land", "steep", "up_to"}}

SHARP = 3.2  # how sharp the borders between the kinds are
# The noise that moves the scores, for each kind its own: (metres long, octaves, how strong).
ALONG = ((130.0, 2, 0.9), (21.0, 3, 0.9))  # in and beside a river
ROUND = ((620.0, 2, 1.0), (48.0, 3, 0.8))  # by a lake and the sea

# How far a place is from the water's edge, as the ground's shader is told it, so that it can draw a bed that is
# narrower than the 2 m between the places that are painted: 0 in the middle of a brook, 1 at its edge, and below 0 to the left
# of its line, so that the middle is right between two places too. In larger water it goes by the height of the ground.
FARTHEST = 6.0  # what it is at most, and where there is no water
NARROWEST, WIDEST = 0.4, 0.8  # metres: how much 1 of it is by a brook, from half as wide as the first to half as wide as the last
HIGHER = 0.35  # and metres of height, by a river of the layout and a lake
UNDER = -0.9  # the least of it there: it still counts as in the water
LEVEL_AT = 200.0  # metres over which the coast looks at the land behind it
BENDS = (3.0, 7.0)  # metres: over how many the bend of a brook is measured, and round how large a circle it is sharp


class SettingsError(ValueError):
    pass


def read_settings(grounds, biomes, path=SETTINGS):
    """The settings; [grounds] are the names that can be painted, and [biomes] those of the land."""
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)
    if set(settings) != set(_KEYS):
        raise SettingsError(f"{path} must have {', '.join(_KEYS)}")
    for part, kinds in settings.items():
        for name, kind in kinds.items():
            unknown = set(kind) - _KEYS[part] | set(kind.get("land", {})) - set(biomes)
            unknown |= ({name, kind.get("bed", name)}) - set(grounds) | set(kind.get("beside", {})) - set(settings["beds"])
            if part == "lakes":
                unknown |= {kind.get("bed", "")} - set(settings["beds"])
            if unknown:
                raise SettingsError(f"{name} in \"{part}\" has an unknown {', '.join(sorted(unknown)) or 'bed'}")
    return settings


def scores(kinds, shares, **known):
    """How well each of [kinds] fits, one row each: [shares] is how much there is of each biome, and [known]
    the fall, the width or the steepness, all at the same places."""
    found = []
    for kind in kinds.values():
        score = np.full(np.shape(next(iter(known.values()))), float(kind.get("base", 0.0)))
        for name in _CURVES & set(kind):
            at, much = np.array(kind[name], np.float64).T
            # Twice as steep or as wide counts as much, whatever it was.
            score += np.interp(np.log(np.maximum(known[name], 1e-5)), np.log(at), much)
        for biome, much in kind.get("land", {}).items():
            if biome in shares:
                score += much * shares[biome]
        found.append(score)
    return np.array(found)


def share_out(points, kinds, noise, sizes):
    """How much there is of each of [kinds], together 1, by the scores [points]."""
    moved = [score + sum(strong * noise(f"bed_{name}_{i}", long, octaves) for i, (long, octaves, strong) in enumerate(sizes))
             for name, score in zip(kinds, points)]
    parts = np.exp(SHARP * (np.array(moved) - np.max(moved, axis=0)))
    return parts / parts.sum(axis=0)


def brook_fall(line):
    """The tangent by which a brook falls about each of its points."""
    return ndimage.gaussian_filter1d(-np.gradient(line[:, streams.LEVEL], streams.STEP), 4.0 / streams.STEP)


def brook_bend(line):
    """How much a brook bends at each of its points: 1 in a sharp bend to the right, and -1 in one to the left."""
    way = np.gradient(line[:, :2], axis=0)
    turn = np.gradient(np.unwrap(np.arctan2(way[:, 1], way[:, 0])), streams.STEP)
    return np.clip(ndimage.gaussian_filter1d(turn, BENDS[0] / streams.STEP) * BENDS[1], -1.0, 1.0)


def across_brook(away, side, width):
    """The place across the water (above) of a brook this [width], [away] metres from its line on that [side] of it."""
    half = np.maximum(width / 2, NARROWEST)
    one = np.minimum(half, WIDEST)
    return np.clip(np.where(side < 0, -1.0, 1.0) * np.maximum(1.0 + (away - half) / one, 0.0), -FARTHEST, FARTHEST)


def across_level(height, level):
    """The same for ground this high, beside or under larger water."""
    return np.clip(1.0 + (height - level) / HIGHER, UNDER, FARTHEST)


def as_colour(across):
    """The place across the water as the blue of the colour map, 0 to 1."""
    return 0.5 + 0.5 * np.clip(across / FARTHEST, -1.0, 1.0)


def land_behind(height, pixel, sea_level, steep):
    """How steep the land round each place is, without the sea: a layer for one of [height], and of how [steep] it is."""
    land = (height > sea_level + 0.5).astype(np.float64)
    size = LEVEL_AT / 2 / pixel
    much = ndimage.gaussian_filter(land, size, mode="nearest")
    return ndimage.gaussian_filter(steep * land, size, mode="nearest") / np.maximum(much, 1e-3)

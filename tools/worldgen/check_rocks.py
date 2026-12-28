#!/usr/bin/env python3
"""Checks the rocks that build_rocks.py laid (#417; docs/design/world-building.md, "The rocks"), on the whole continent.

    tools/worldgen/check_rocks.py [--world DIR]

It reads the files as the game does, and goes over every rock: none may hang above the ground or be under it, reach over a road, into a river, a lake, a
settlement or the mouth of a cave, or, but for those of a coast, into the sea, or lie in a forest that has trees; and between two that one can bump against there is
room to walk, or no gap. It says how many there are in each region, and exits 1 when something is wrong.
"""

import argparse
import json
import os
import sys

import ground_env

PROG = "check_rocks.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

import build_rocks  # noqa: E402
import build_trees  # noqa: E402
import fallen  # noqa: E402
import rocks  # noqa: E402
import settlements  # noqa: E402
import stands  # noqa: E402

HANGS = 0.05  # metres that the lowest side of a rock can be above the ground: less than one sees
LEAST_SEEN = 0.03  # metres of it that are above the ground
NARROWEST = 2.0 * fallen.ROOM - 0.02  # metres to walk through


def read(world, what="rocks"):
    """The facts of the rocks, the kind of each, by its number, and their numbers; or of what else is in files such as theirs."""
    with open(os.path.join(world, what, f"{what}.json"), encoding="utf-8") as f:
        facts = json.load(f)
    with open(os.path.join(world, what, f"{what}.bin"), "rb") as f:
        table = np.frombuffer(f.read(4 * 6 * facts["squares"]), "<i4").reshape(-1, 6)
        numbers = np.frombuffer(f.read(), "<f4").reshape(-1, rocks.NUMBERS).astype(np.float64)
    kind = np.zeros(len(numbers), np.int64)
    for _, _, one, _, first, count in table:
        kind[first:first + count] = one
    return facts, kind, numbers


class Heights:
    """The height of the ground anywhere, tile by tile."""

    def __init__(self, tiles):
        self.tiles = tiles

    def at(self, x, z):
        found = np.full(len(x), np.nan)
        half, side = self.tiles.size / 2, self.tiles.side
        columns, rows = (np.clip(((v + half) // side).astype(int), 0, self.tiles.across - 1) for v in (x, z))
        for row, column in np.unique(np.column_stack([rows, columns]), axis=0):
            some = (rows == row) & (columns == column)
            grid = self.tiles.grid(f"x{column}z{row}")
            found[some] = stands.Land.at(argparse.Namespace(grid=grid), self.tiles.read(grid).astype(np.float64), x[some], z[some])
        return found


def turned(numbers, x, y, z):
    """Where a place on each rock is, from its origin: x, y and z in its own axes, at its size."""
    qx, qy, qz, qw = (numbers[:, i, None] for i in range(4, 8))
    tx, ty, tz = 2 * (qy * z - qz * y), 2 * (qz * x - qx * z), 2 * (qx * y - qy * x)
    return x + qw * tx + qy * tz - qz * ty, y + qw * ty + qz * tx - qx * tz, z + qw * tz + qx * ty - qy * tx


class Pieces:
    """Rocks, or what else lies as they do, of these [names], and what they cover: "circles", how "wide" those are and "whose"; and the "problems" that are found."""

    def __init__(self, builder, names, kind, numbers):
        self.builder, self.names, self.kind, self.numbers = builder, names, kind, numbers
        self.about = [builder.settings["kinds"][name] for name in names]
        self.x, self.y, self.z, self.size, self.high = (numbers[:, i] for i in (0, 1, 2, 3, 8))
        self.ground, self.problems = Heights(builder.tiles), []
        circles, wide, whose = [], [], []
        ahead = turned(numbers, np.ones((len(self.x), 1)), np.zeros((len(self.x), 1)), np.zeros((len(self.x), 1)))
        ways = np.arctan2(ahead[2][:, 0], ahead[0][:, 0])
        for i in range(len(self.x)):
            some, how_wide = rocks.covered(self.about[kind[i]], self.size[i], ways[i])
            circles.append(some + (self.x[i], self.z[i]))
            wide.append(how_wide)
            whose.append(np.full(len(some), i))
        self.circles, self.wide, self.whose = np.concatenate(circles), np.concatenate(wide), np.concatenate(whose)
        self.deep, self.top = (np.array([one[key] for one in self.about])[kind] * self.size * self.high for key in ("deep", "top"))

    def none(self, which, text):
        some = np.flatnonzero(which)
        if len(some):
            places = ", ".join(f"{self.names[self.kind[i]]} at {self.x[i]:.0f}, {self.z[i]:.0f}" for i in some[:4])
            self.problems.append(f"{len(some)} {self.builder.what} {text}: {places}")

    def any_of(self, which):
        found = np.zeros(len(self.x), bool)
        found[self.whose[which]] = True
        return found

    def check_height(self):
        """None may hang above the ground or be under it."""
        foot = np.array([one["foot"] for one in self.about])[self.kind] * self.size[:, None]
        turns = 2.0 * np.pi * np.arange(foot.shape[1]) / foot.shape[1]
        low_x, low_y, low_z = turned(self.numbers, foot * np.cos(turns), -self.deep[:, None] * np.ones(len(turns)), foot * np.sin(turns))
        under = self.ground.at((self.x[:, None] + low_x).ravel(), (self.z[:, None] + low_z).ravel()).reshape(foot.shape)
        self.none((self.y[:, None] + low_y - under).max(axis=1) > HANGS, "hang above the ground")
        self.none(self.y + self.top - self.ground.at(self.x, self.z) < LEAST_SEEN, "are under the ground")

    def check_place(self, of_sea):
        """None may reach into water, but those [of_sea] into that, over a road, or into a settlement or the mouth of a cave."""
        builder, circles, wide = self.builder, self.circles, self.wide
        self.none(self.any_of(builder.water.beside(*circles.T, 8.0) < wide), "reach into a river or a brook")
        self.none(self.any_of(builder.roads.beside(*circles.T, 8.0) < wide), "reach over a road")
        height = self.ground.at(*circles.T)
        self.none(self.any_of(height < builder.painter.lake_level_at(*circles.T)), "lie in a lake")
        self.none(self.any_of(height < builder.painter.sea_level) & ~of_sea, "lie in the sea")
        in_town = np.zeros(len(wide), bool)
        for place in builder.layout.get("settlements", []):
            if place.get("underground") or place["id"] in getattr(builder, "grows_in", ()):
                continue
            if "outline" in place:
                in_town |= rocks.inside_outline(*circles.T, place["outline"]) > -wide
            else:
                in_town |= np.hypot(circles[:, 0] - place["at"][0], circles[:, 1] - place["at"][1]) < place["radius"] + wide
        self.none(self.any_of(in_town) & ~self.any_of(settlements.by_water(builder.layout, *circles.T)), "lie in a settlement")
        self.none(self.any_of(np.any([np.hypot(circles[:, 0] - cave["mouth"][0], circles[:, 1] - cave["mouth"][1]) < build_trees.BY_CAVE + wide for cave in builder.caves], axis=0)), "lie at the mouth of a cave")


def check(world, layout, caves, forests, what):
    settings = rocks.read_settings(what)
    facts, kind, numbers = read(world)
    builder = build_rocks.Builder(world, layout, caves, forests, settings)
    if facts["ground"] != builder.ground["input"]:
        return ["the rocks are of an earlier ground: run build_rocks.py"]
    names = facts["kinds"]
    pieces = Pieces(builder, names, kind, numbers)
    pieces.check_height()
    pieces.check_place(np.array([name.startswith("coast_") for name in names])[kind])
    x, z, top, problems = pieces.x, pieces.z, pieces.top, pieces.problems
    circles, wide, whose = pieces.circles, pieces.wide, pieces.whose
    pieces.none(pieces.any_of(np.any([rocks.inside_outline(*circles.T, outline) > -wide for outline in builder.forests] or [np.zeros(len(wide), bool)], axis=0)), "lie in a forest that has trees")

    # Between two solid ones one can walk, or there is no gap.
    solid = (top > rocks.STEPPED_OVER)[whose]
    at, how_wide, of = circles[solid], wide[solid], whose[solid]
    narrow = 0
    for first in range(0, len(at), 200000):
        some = np.s_[first:first + 200000]
        for limit in (2.0, 40.0):
            # The small ones among each other, and then each with the large ones.
            few = np.flatnonzero(how_wide > 2.0) if limit > 2.0 else np.flatnonzero(how_wide <= 2.0)
            if not len(few):
                continue
            pairs = cKDTree(at[some]).sparse_distance_matrix(cKDTree(at[few]), float(how_wide[some].max() if limit > 2.0 else 2.0) + float(how_wide[few].max()) + 1.1, output_type="ndarray")
            i, j, away = pairs["i"] + first, few[pairs["j"]], pairs["v"]
            gap = away - how_wide[i] - how_wide[j]
            narrow += int(((gap > 0.35) & (gap < NARROWEST) & (of[i] != of[j]) & ~_closed(gap, i, j, of)).sum())
    print(f"{len(x)} rocks; {narrow} times there is a gap between two that one can't walk through")
    region = builder.regions.at(x, z)
    for number, name in enumerate(settings["regions"]):
        some = region == number
        print(f"  {name}: {int(some.sum())}, of which {int((some & (top > 2.0)).sum())} higher than a person; " + ", ".join(f"{count} {names[one]}" for one, count in enumerate(np.bincount(kind[some], minlength=len(names))) if count))
    if narrow > 0.02 * len(x):
        problems.append(f"too many gaps that one can't walk through: {narrow}")
    if len(facts["landmarks"]) != len(settings["landmarks"]):
        problems.append("not all landmarks of rocks.json are there")
    return problems


def _closed(gap, i, j, of):
    """Of those pairs, the ones whose two rocks touch by other circles of theirs."""
    keys = np.minimum(of[i], of[j]) * (int(of.max()) + 1) + np.maximum(of[i], of[j])
    touching = np.unique(keys[gap <= 0.0])
    return np.isin(keys, touching)


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Checks the rocks of the continent.")
    parser.add_argument("--world", default=os.path.join(build_trees.REPO, "world_build"))
    parser.add_argument("--layout", default=os.path.join(build_trees.WORLD_DATA, "layout.json"))
    parser.add_argument("--caves", default=os.path.join(build_trees.WORLD_DATA, "caves.json"))
    parser.add_argument("--forests", default=stands.SETTINGS)
    parser.add_argument("--rocks", default=rocks.SETTINGS)
    args = parser.parse_args()
    try:
        problems = check(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.rocks)
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole rocks in {args.world} (run build_rocks.py first): {error!r}", file=sys.stderr)
        return 2
    for problem in problems:
        print(f"PROBLEM: {problem}")
    print("The rocks are fine." if not problems else f"{len(problems)} problems.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

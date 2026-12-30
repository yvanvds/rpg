"""The trees that hold the bridges of living roots (#464; docs/design/world-building.md, "The bridge willows"), for build_groves.py.

data/world/root_bridges.json says where the bridges are, each over a brook on a path or a track, and where its two trees stand. The bridges themselves are assets, which
tools/generate_root_bridges.gd made for those places, and RootBridges puts them in the world. What stands or lies in the way of one, or in the trunk or the middle of the crown of its trees, goes; nothing else moves.
"""

import json
import os

import numpy as np

import build_meadows
import build_trees

SETTINGS = os.path.join(build_trees.WORLD_DATA, "root_bridges.json")
PAST = 2.0  # metres past the ends of a bridge that are kept free too
HALF = 1.3  # and from its middle to its sides
SURELY = 0.01  # the chance of a tree by which the game leaves it out from afar: such a one it never does
IN_CROWN = (0.35, 0.5)  # of the crown of its tree, and of that of another, that they keep from each other


def read(path=SETTINGS):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def way(bridge):
    """(The way over a bridge, the way to the right of that): each x and z."""
    turn = np.radians(bridge["heading"])
    return np.array([np.sin(turn), -np.cos(turn)]), np.array([np.cos(turn), np.sin(turn)])


def place(bridge, tree):
    ahead, right = way(bridge)
    return np.array(bridge["at"]) + tree["along"] * ahead + tree["aside"] * right


class Bridges:
    """Those of the [settings] that are in the world of the [builder], whose trees are of the [kinds]."""

    def __init__(self, settings, builder, kinds):
        self.all, found, self.of = [], [], []
        names = list(kinds)
        for bridge in settings["bridges"]:
            if max(map(abs, bridge["at"])) >= builder.half - 20.0:
                continue
            self.all.append(bridge)
            for tree in bridge["trees"]:
                x, z = np.round(place(bridge, tree), 2)
                side = build_meadows.PIECE * builder.tiles.pixel
                land = build_meadows.Land(builder.tiles, (np.floor(x / side) * side, np.floor(z / side) * side))
                at = np.array([x]), np.array([z])
                # It is turned so that it leans over the middle of the bridge.
                over = np.subtract(bridge["at"], (x, z))
                turn = np.radians(settings["leans"][tree["kind"]]) - np.arctan2(over[1], over[0])
                found.append((names.index(tree["kind"]), x, float(land.at(land.height, *at)[0]), z, turn % (2.0 * np.pi), tree["size"], tree["size"], np.tan(np.radians(float(land.at(land.slope, *at)[0]))), SURELY, 0.0))
                self.of.append(bridge)
        found = np.array(found, np.float64).reshape(-1, 1 + build_trees.NUMBERS)
        self.kind, self.numbers = found[:, 0].astype(int), found[:, 1:]
        self.crowns = np.array([kinds[names[kind]]["crown"] for kind in self.kind]) * self.numbers[:, 4]
        self.free = np.array([kinds[names[kind]]["free"] for kind in self.kind]) * self.numbers[:, 4]

    def forests(self, names):
        """The number of the forest of each tree among the [names], and -1 for those in the open land."""
        return np.array([names.index(bridge["forest"]) if bridge.get("forest") in names else -1 for bridge in self.of], int)

    def in_the_way(self, x, z, crown, free):
        """Which of the things at those places, so wide and with so much free ground round them, are in the way of one."""
        found = np.zeros(len(x), bool)
        for bridge in self.all:
            ahead, right = way(bridge)
            along, aside = ((x - bridge["at"][0]) * one[0] + (z - bridge["at"][1]) * one[1] for one in (ahead, right))
            past = np.maximum(np.maximum(-bridge["from"] - PAST - along, along - bridge["to"] - PAST), 0.0)
            found |= np.hypot(past, np.maximum(np.abs(aside) - HALF - abs(bridge.get("kink", 0.0)), 0.0)) < free
        for (at_x, _, at_z, *_), own, own_free in zip(self.numbers, self.crowns, self.free):
            found |= np.hypot(x - at_x, z - at_z) < np.maximum(IN_CROWN[0] * own + IN_CROWN[1] * crown, own_free + free)
        return found

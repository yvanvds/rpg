"""The guard trees (#460; docs/design/world-building.md, "The guard trees"): where they stand, for wonders.py, which puts them there, and paint.py and build_meadows.py, which keep bare the ring that
each beats round itself. It needs numpy.

data/world/guard_trees.json lists them. Each "lies" at x, z and looks so many degrees, as the places of wonders.json do: that is the way in which one looks who comes for what it "guards". How far it
strikes, for one of size 1, is in assets/wonders/sizes.json, where its mesh says it. "litter" is what lies in the ring, with "at" and "count" of a tree, from where to where as shares of that reach.
"""

import json
import os

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
FILE = "guard_trees.json"
FOLDER = os.path.join(HERE, "..", "..", "data", "world")
SIZES = os.path.join(HERE, "..", "..", "assets", "wonders", "sizes.json")
TREE = {"id", "name", "why", "guards", "kind", "lies", "size"}
SEEN_FROM = 9.0  # metres outside the ring from where one looks at it
KEEPS_OFF = 1.5  # metres round the ring in which nothing else of the wonders is
STEP = 1.1  # metres between the places in a ring that have to be free, and how much each covers
COVERS = 0.6
EDGE = (0.9, 1.5)  # metres that the edge of the ring wanders, and over which the grass comes back


def read(folder=FOLDER, sizes=SIZES):
    """(The trees that the guard_trees.json in [folder] lists, each with how far it "strikes" in metres; its "litter"). None when there is no such file."""
    path = os.path.join(folder, FILE)
    if not os.path.exists(path):
        return [], []
    with open(path, encoding="utf-8") as f:
        found = json.load(f)
    with open(sizes, encoding="utf-8") as f:
        sizes = json.load(f)
    for tree in found["trees"]:
        if set(tree) != TREE:
            raise ValueError(f"{FILE}: {tree.get('id')} needs {', '.join(sorted(TREE))}, and nothing more")
        if "strikes" not in sizes.get(tree["kind"], {}):
            raise ValueError(f"{FILE}: {tree['id']} is of the kind {tree['kind']}, which is no guard tree")
        tree["strikes"] = round(sizes[tree["kind"]]["strikes"] * tree["size"], 2)
    return found["trees"], found["litter"]


def places(folder=FOLDER, sizes=SIZES):
    """Each as a place of wonders.json; with its "ring", how far it strikes, and what it "guards"."""
    trees, litter = read(folder, sizes)
    return [{"id": tree["id"], "name": tree["name"], "why": tree["why"], "from": [0.0, -tree["strikes"] - SEEN_FROM], "lies": tree["lies"], "clear": tree["strikes"] + KEEPS_OFF, "seed": 46001 + number,
             "cover": "snowy", "pieces": [{"kind": tree["kind"], "at": [0.0, 0.0], "way": 0.0, "size": tree["size"]}],
             "round": [{**some, "at": [share * tree["strikes"] for share in some["at"]]} for some in litter], "ring": tree["strikes"], "guards": tree["guards"]} for number, tree in enumerate(trees)]


def rings(folder=FOLDER, sizes=SIZES):
    """x, z and how far it strikes, of each."""
    return np.array([[*tree["lies"][:2], tree["strikes"]] for tree in read(folder, sizes)[0]], np.float64).reshape(-1, 3)


def within(x, z, reach):
    """Places all over the ring round x, z."""
    side = np.arange(-reach, reach + STEP, STEP)
    aside, ahead = (some.ravel() for some in np.meshgrid(side, side))
    good = np.hypot(aside, ahead) <= reach
    return x + aside[good], z + ahead[good]


def beaten(rings_, x, z, noise):
    """How bare the ground is, 0 to 1, at the places x, z, given a [noise](channel, wavelength, octaves) there."""
    found = np.zeros(np.shape(x), np.float32)
    for at_x, at_z, reach in rings_:
        if np.min(np.hypot(np.clip(at_x, np.min(x), np.max(x)) - at_x, np.clip(at_z, np.min(z), np.max(z)) - at_z)) < reach + 4.0:
            away = np.hypot(x - at_x, z - at_z) - reach - EDGE[0] * noise("bare_near", 5.0, 2)
            share = np.clip(0.5 - away / EDGE[1], 0.0, 1.0)
            found = np.maximum(found, share * share * (3.0 - 2.0 * share))
    return found

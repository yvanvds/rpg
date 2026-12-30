"""What is chosen over a whole forest: which old trees are hollow, the rare, the named and the magical trees, and the forsaken places (hollows.py, rarities.py, magical.py, forsaken.py). For build_trees.py.

All else goes by the place, and so a piece of a forest grows alone as it does in the whole (#483). But what is the best place for one of these is only known when all are looked at. So a build of the whole
world writes down what was chosen, in world_build/trees/raw/choices.json, and one of a few tiles puts the same there again. When the settings of such a step are others since, that can't be: then the tiles choose
for themselves, as if they were all of the forest, with as many as fall to their share. That shows how it looks, and not where the whole world will have it.
"""

import hashlib
import json

import numpy as np
from scipy.spatial import cKDTree

import fallen
import stands

FILE = "choices.json"
STEPS = {"hollow": "the hollow trees", "rare": "the rare trees and those with a name", "magical": "the magical trees", "forsaken": "the forsaken places"}


class Choices:
    """Of trees of those [kinds], and of what lies there of those [pieces]: as they were [made] by a build of the whole world, or to be made now, when that is None."""

    def __init__(self, kinds, pieces, made=None):
        self.kinds, self.names, self.pieces, self.made = kinds, list(kinds), list(pieces), made
        self.new = {}  # What to write down: forest -> step -> what was chosen.
        self.others = set()  # The steps that a few tiles took for themselves: (forest, step).

    def settle(self, name, step, about, trees, grid, make):
        """Takes a [step] in the forest of that [name], or puts what it chose there again. It goes by the settings [about]. Returns the [trees] as they are then, (the kinds, the numbers) of what more lies there, and
        those with a name; of what was chosen before only what is on [grid]. [make](alone) takes the step itself, and changes the [trees] in place; [alone] says that it has no more than some tiles to choose from."""
        by = self._by(about)
        if self.made is not None:
            before = self.made.get(name, {}).get(step)
            if before is not None and before["by"] == by:
                return self._again(before, trees, grid)
            self.others.add((name, step))
            return make(True)
        was = trees.only(np.arange(len(trees)))
        after, (kind, numbers), named = make(False)
        count = len(was)
        turned = ~((after.turn[:count] == was.turn) | (np.isnan(after.turn[:count]) & np.isnan(was.turn)))
        changed = np.flatnonzero((after.kind[:count] != was.kind) | (after.size[:count] != was.size) | turned)
        self.new.setdefault(name, {})[step] = {"by": by, "changed": self._rows(after.only(changed)), "added": self._rows(after.only(np.arange(count, len(after)))),
                                               "lies": [[self.pieces[piece], *(float(v) for v in some)] for piece, some in zip(kind, numbers)], "named": named}
        return after, (kind, numbers), named

    def places(self, name, about, make):
        """The forsaken places of a forest, by the settings [about]: those that were chosen, or what [make]() gives."""
        by = self._by(about)
        if self.made is None:
            found = make()
            self.new.setdefault(name, {})["forsaken"] = {"by": by, "places": found}
            return found
        before = self.made.get(name, {}).get("forsaken")
        if before is None or before["by"] != by:
            raise stands.SettingsError(f"forests.json: the forsaken places of {name} are chosen in the whole of it, and their settings are others now: that needs a build without --only")
        return before["places"]

    def _by(self, about):
        """A sign of the settings that a step goes by, with those of the kinds that they name."""
        text = json.dumps(about, sort_keys=True)
        return hashlib.md5((text + json.dumps({name: kind for name, kind in self.kinds.items() if f'"{name}"' in text}, sort_keys=True)).encode()).hexdigest()

    def _rows(self, trees):
        return [[float(x), float(z), self.names[kind], float(size), None if np.isnan(turn) else float(turn)] for x, z, kind, size, turn in zip(trees.x, trees.z, trees.kind, trees.size, trees.turn)]

    def _trees(self, rows, grid, dtype):
        size = (grid.count - 1) * grid.pixel
        rows = [row for row in rows if grid.x0 <= row[0] <= grid.x0 + size and grid.z0 <= row[1] <= grid.z0 + size]
        x, z, wide, turn = (np.array([row[i] if row[i] is not None else np.nan for row in rows], np.float64) for i in (0, 1, 3, 4))
        return stands.Trees(x, z, np.array([self.names.index(row[2]) for row in rows], dtype), wide, turn)

    def _again(self, before, trees, grid):
        changed, added = (self._trees(before[key], grid, trees.kind.dtype) for key in ("changed", "added"))
        if len(changed) and len(trees):
            away, which = cKDTree(trees.places()).query(changed.places())
            # One that is no longer there has nothing to become.
            still = away < 1e-6
            for name in ("kind", "size", "turn"):
                getattr(trees, name)[which[still]] = getattr(changed, name)[still]
        after = trees.and_also(added)
        near = cKDTree(after.places()) if len(after) else None
        named = [dict(one) for one in before["named"] if near is not None and near.query((one["x"], one["z"]))[0] < 0.1]
        kind = np.array([self.pieces.index(row[0]) for row in before["lies"]], np.int64)
        return after, (kind, np.array([row[1:] for row in before["lies"]], np.float64).reshape(-1, fallen.NUMBERS)), named

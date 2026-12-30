"""Building only some tiles again, in a world that is built already (#483; docs/design/world-building.md, "A few tiles at a time"): what the builders share of that.

A builder with --only works out what stands or lies in those tiles, looking as far round them as decides on it, and puts that in its files in the place of what was there; all else stays as it is.
A thing belongs to the tile in which the square of the file lies that has it, so to the one that its place is in.
"""

import json
import os

import numpy as np

import stands
import tiles

ROW = 6  # numbers of a square in a file: its column and row, the kind, the forest, its first one and how many it has


def add_to(parser):
    """Adds --only to the arguments of a tool."""
    parser.add_argument("--only", action="append", metavar="TILE", help="only this tile of the ground, such as x3z3 (repeatable), in a world that is built already; the others stay as they are")


def read_json(path):
    """What is in that file, or None when it is not there."""
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def of(names, world, file, what, tool):
    """The Tiles with those [names] of the built [world], and what the json [file] in it says of the [what] that [tool] made there; or, without names, for all of the world, None and None."""
    if not names:
        return None, None
    some, before = Tiles(names, *tiles.Tiles.built(os.path.join(world, "ground"))), read_json(os.path.join(world, file))
    some.check(before, what, tool)
    return some, before


class Tiles:
    """Those of the [names] of the [ground], a tiles.Tiles, whose ground.json is [facts]."""

    def __init__(self, names, ground, facts):
        there = ground.names()
        unknown = [name for name in names if name not in there]
        if unknown:
            raise stands.SettingsError(f"--only {unknown[0]}: there is no such tile; they are {there[0]} to {there[-1]}")
        self.names, self.ground, self.facts = [name for name in there if name in names], ground, facts
        half = ground.size / 2
        self.boxes = [tuple(at * ground.side - half for at in (column, row, column + 1, row + 1)) for column, row in map(ground.place, self.names)]

    def __str__(self):
        return ", ".join(self.names)

    def each(self):
        """Each of them alone."""
        return [Tiles([name], self.ground, self.facts) for name in self.names]

    def have(self, x, z, more=0.0):
        """Which places are in one of them, or at most so many metres farther."""
        found = np.zeros(np.shape(x), bool)
        for x0, z0, x1, z1 in self.boxes:
            found |= (x >= x0 - more) & (x < x1 + more) & (z >= z0 - more) & (z < z1 + more)
        return found

    def reach(self, grid, more=0.0):
        """Whether one of them, or what is at most so many metres farther, has some of that [grid]."""
        size = (grid.count - 1) * grid.pixel
        return any(x0 - more < grid.x0 + size and x1 + more > grid.x0 and z0 - more < grid.z0 + size and z1 + more > grid.z0 for x0, z0, x1, z1 in self.boxes)

    def corners(self, side, more=0):
        """Of the squares of [side] metres in the world, those that lie in one of them, and so many [more] round it: column and row, in the order of the world."""
        half, across = self.ground.size / 2, round(self.ground.size / side)
        found = set()
        for box in self.boxes:
            x0, z0, x1, z1 = (round((v + half) / side) for v in box)
            found |= {(row, column) for row in range(max(z0 - more, 0), min(z1 + more, across)) for column in range(max(x0 - more, 0), min(x1 + more, across))}
        return [(column, row) for row, column in sorted(found)]

    def check(self, there, what, tool):
        """Says so when [what] is there, by its facts [there], or None, can't get some tiles again: when it is not there, or was made for a ground of which other tiles changed since. [tool] makes it."""
        if there is None:
            raise stands.SettingsError(f"--only needs a world in which the {what} are built already: run {tool} without it first")
        if there["ground"] != self.facts["input"]:
            changed = [name for name in self.ground.names() if self.facts["tiles"].get(name) != there["ground"] and name not in self.names]
            if changed:
                raise stands.SettingsError(f"the {what} are those of another ground, in {len(changed)} more tiles ({', '.join(changed[:4])}{', ...' if len(changed) > 4 else ''}): run {tool} without --only")


def in_order(kind, numbers, forest, cell):
    """Puts what stands or lies somewhere in the order of the files: kind by kind, and in each the squares, of [cell] metres, one after another. Returns the numbers of all, and for each
    square its column and row, the kind, its forest, its first one and how many it has."""
    squares = np.floor(numbers[:, [0, 2]] / cell).astype(np.int64)
    order = np.lexsort((numbers[:, 0], numbers[:, 2], squares[:, 0], squares[:, 1], kind))
    keys = np.column_stack([kind, squares, forest])[order]
    first = np.flatnonzero(np.any(np.diff(keys, axis=0, prepend=keys[:1] - 1), axis=1)) if len(keys) else np.zeros(0, np.int64)
    return numbers[order], np.column_stack([keys[first][:, [1, 2, 0, 3]], first, np.diff(np.append(first, len(keys)))])


class Squares:
    """What stands or lies somewhere, as the files have it (in_order()): the [table] of the squares, and the [numbers] of all, as many for each."""

    def __init__(self, numbers, table):
        self.numbers, self.table = np.asarray(numbers, np.float32), np.asarray(table, np.int64).reshape(-1, ROW)

    @classmethod
    def read(cls, path, squares, many):
        with open(path, "rb") as f:
            table = np.frombuffer(f.read(4 * ROW * int(squares)), "<i4").reshape(-1, ROW)
            return cls(np.frombuffer(f.read(), "<f4").reshape(-1, many), table)

    def write(self, path):
        with open(path, "wb") as f:
            f.write(self.table.astype("<i4").tobytes() + self.numbers.astype("<f4").tobytes())

    def __len__(self):
        return len(self.numbers)

    def kinds(self):
        """The number of the kind of each."""
        return np.repeat(self.table[:, 2], self.table[:, 5])

    def forests(self):
        return np.repeat(self.table[:, 3], self.table[:, 5])

    def lie_in(self, some, cell, more=0.0):
        """Which of the squares, of [cell] metres, lie in the Tiles [some], or at most so many metres farther."""
        return some.have((self.table[:, 0] + 0.5) * cell, (self.table[:, 1] + 0.5) * cell, more)

    def only(self, which):
        """Those in [which] of the squares."""
        return self._of(self.numbers, self.table[which])

    def and_also(self, others):
        """With the [others], whose squares are not among these, in the order of the files."""
        table = np.concatenate([self.table, others.table + [0, 0, 0, 0, len(self), 0]])
        return self._of(np.concatenate([self.numbers, others.numbers.reshape(-1, self.numbers.shape[1])]), table[np.lexsort((table[:, 0], table[:, 1], table[:, 2]))])

    @staticmethod
    def places_of(table):
        """Where in the numbers those of each square of a [table] are, one after another."""
        first = np.cumsum(table[:, 5]) - table[:, 5]
        return np.repeat(table[:, 4] - first, table[:, 5]) + np.arange(int(table[:, 5].sum()))

    def _of(self, numbers, table):
        which, table = self.places_of(table), table.copy()
        table[:, 4] = np.cumsum(table[:, 5]) - table[:, 5]
        return Squares(numbers[which], table)

    def with_kinds(self, were, now, what, tool):
        """The same, when the kinds that [were] in the list of the file are those in the list [now]. A kind that is still there and in no list any more needs all of the world again."""
        number = np.array([now.index(name) if name in now else -1 for name in were] or [0])
        table = self.table.copy()
        table[:, 2] = number[table[:, 2]]
        gone = sorted({were[kind] for kind in self.table[table[:, 2] < 0, 2]})
        if gone:
            raise stands.SettingsError(f"there is no kind {', '.join(gone)} any more, but other tiles still have {what} of it: run {tool} without --only")
        order = np.argsort(table[:, 2], kind="stable")
        return self._of(self.numbers, table[order])


def put_in(some, squares, path, facts, names, cell, what, tool):
    """The Squares of the file at [path], whose json has those [facts], with what the new [squares] have in the Tiles [some] in the place of what it has there. [names] are the kinds now,
    and [cell] how many metres long a square is; [tool] makes [what] is in the file."""
    there = Squares.read(path, facts["squares"], squares.numbers.shape[1])
    there = there.only(~there.lie_in(some, cell)).with_kinds(facts["kinds"], names, what, tool)
    return there.and_also(squares.only(squares.lie_in(some, cell)))


def listed_in(some, now, before, place=lambda one: one["at"], key=lambda one: one["id"]):
    """A list of things, each with its [place] and a [key] that is its own, as it was [before], but with what is in the Tiles [some] as it is [now]: what is new comes last."""
    def is_in(one):
        x, z = place(one)
        return bool(some.have(np.array([float(x)]), np.array([float(z)]))[0])

    new = {}
    for one in now:
        if is_in(one):
            new.setdefault(key(one), []).append(one)
    found = []
    for one in before:
        if new.get(key(one)):
            found.append(new[key(one)].pop(0))
        elif not is_in(one):
            found.append(one)
    return found + [one for left in new.values() for one in left]

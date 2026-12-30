"""Has Godot finish the raw trees of a builder (finish_trees.gd), and writes them as TreeField reads them: for build_trees.py, build_groves.py and build_meadows.py.

It writes in one folder trees.bin; canopy.bin, the map of the crowns (canopy.py); and last trees.json, which says what is in those. A build of a few tiles (#483) has Godot finish those of them alone, and puts
them between the others, which were finished before.
"""

import hashlib
import json
import os
import subprocess
import tempfile

import numpy as np

import canopy
import some_tiles
import stands

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
NUMBERS = 12  # of each tree in trees.bin


class NotFinished(Exception):
    """Godot could not finish them: with what it printed."""


def signature(path):
    """Which trees those of that trees.json are, or "" when there are none: as WonderField works it out too."""
    if not os.path.exists(path):
        return ""
    with open(path, "rb") as f:
        return hashlib.md5(f.read()).hexdigest()


def finish(folder, facts, squares, lying, godot, some=None, has_roof=True):
    """Finishes the raw trees in [squares], a some_tiles.Squares, and writes them in [folder], with what is [lying] between them. trees.json gets those [facts], and what is known then. With the
    some_tiles.Tiles [some] these are all that stands and lies in those, and in the others all stays that is there. Only trees that have a roof get a map of it ([has_roof]). Returns the trees."""
    path = os.path.join(folder, "trees.json")
    were = some_tiles.read_json(path) if some is not None else None
    if were is not None:
        kept, still_lying = _others(folder, facts, were, some, lying.numbers.shape[1])
    with tempfile.TemporaryDirectory(dir=folder, prefix="raw_") as raw:
        squares.write(os.path.join(raw, "trees.raw"))
        with open(os.path.join(raw, "trees.json"), "w", encoding="utf-8") as f:
            json.dump({**facts, "count": len(squares), "squares": len(squares.table)}, f)
        done = subprocess.run([godot, "--headless", "--path", REPO, "-s", "res://tools/worldgen/finish_trees.gd", "--", raw, folder], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
        made = some_tiles.read_json(os.path.join(raw, "made.json"))
        if done.returncode or "FINISHED" not in done.stdout or made is None:
            raise NotFinished(f"{done.stdout}\nGodot could not finish the trees, and exited with {done.returncode}. When it can't load a texture or a model, run `godot --headless --import` first, and then this again")
        trees = some_tiles.Squares.read(os.path.join(raw, "trees.bin"), len(squares.table), NUMBERS)
    hollows, crowns = made["hollows"], made["crowns"]
    if were is not None:
        still = _hollow_ids(kept, facts, {one["kind"] for one in were["hollows"]})
        hollows = sorted([one for one in were["hollows"] if one["id"] in still] + hollows, key=lambda one: one["id"])
        of_kind = dict(zip(were["kinds"], were["crowns"]))
        crowns = [crown or of_kind.get(name) for crown, name in zip(crowns, facts["kinds"])]
        trees, lying = kept.and_also(trees), still_lying.and_also(lying)
        facts = {**facts, "since": [*were.get("since", []), {"trees": signature(path), "tiles": some.names}]}
    facts = {**facts, "count": len(trees), "squares": len(trees.table), "fallen": {**facts["fallen"], "count": len(lying), "squares": len(lying.table)}, "hollows": hollows, "crowns": crowns}
    roof, facts["canopy"] = canopy.of(trees.table, trees.numbers, [crown or (0.0, 0.0) for crown in crowns])
    # Until all is there, there is none.
    if os.path.exists(path):
        os.remove(path)
    trees.write(os.path.join(folder, "trees.bin"))
    lying.write(os.path.join(folder, "fallen.bin"))
    if has_roof:
        roof.tofile(os.path.join(folder, "canopy.bin"))
    with open(path + ".part", "w", encoding="utf-8") as f:
        json.dump(facts, f, indent=1)
        f.write("\n")
    os.replace(path + ".part", path)
    return trees


def _others(folder, facts, were, some, of_lying):
    """What stands and what lies in the tiles that are not among [some], by the trees.json that [were] there, with the kinds that [facts] have."""
    if "crowns" not in were:
        raise stands.SettingsError(f"the trees in {folder} were built before one could build only some tiles (#483): build all of them once, without --only")
    if [one["id"] for one in facts["forests"]] != [one["id"] for one in were["forests"]]:
        raise stands.SettingsError(f"the trees in {folder} are of other forests or regions than there are now: build all of them, without --only")
    found = []
    for name, squares, before, now, many in (("trees.bin", were["squares"], were["kinds"], facts["kinds"], NUMBERS), ("fallen.bin", were["fallen"]["squares"], were["fallen"]["kinds"], facts["fallen"]["kinds"], of_lying)):
        there = some_tiles.Squares.read(os.path.join(folder, name), squares, many)
        found.append(there.only(~there.lie_in(some, facts["cell"])).with_kinds(before, now, name, "it"))
    return found


def _hollow_ids(trees, facts, kinds):
    """The ids that finish_trees.gd gives those of the [trees] that are of one of the [kinds]."""
    kind = trees.kinds()
    which = np.flatnonzero(np.isin(kind, [i for i, name in enumerate(facts["kinds"]) if name in kinds]))
    forest, places = trees.forests()[which], trees.numbers[which][:, [0, 2]].astype(np.float64)
    places = (np.sign(places) * np.floor(np.abs(places) + 0.5)).astype(int)
    return {f"{facts['forests'][number]['id']}_{x}_{z}" for number, (x, z) in zip(forest, places)}

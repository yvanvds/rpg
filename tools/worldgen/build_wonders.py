#!/usr/bin/env python3
"""Puts the mushrooms, the crystals and the ice on the built ground (#419; docs/design/world-building.md, "Mushrooms, crystals and ice").

    tools/worldgen/build_trees.py        # first: the forests, on the detailed ground
    tools/worldgen/build_rocks.py        # and the rocks
    tools/worldgen/build_wonders.py      # then this: world_build/wonders/
    tools/worldgen/build_wonders.py --only x3z3   # only those of a tile of the ground (repeatable), to try something: "A few tiles at a time" there
    tools/worldgen/check_wonders.py      # and check them

data/world/wonders.json says which there are, where and how many; wonders.py places them, between the trees, the dead wood and the rocks that are there, none of which it moves. So
run it again after build_trees.py or build_rocks.py: a forest that has got trees gets its own then. How large each kind is, is in assets/wonders/sizes.json, which
tools/generate_wonders.gd writes. For the brackets on the trunks it needs Godot. It writes in world_build/wonders/:

- wonders.bin: where which stand, square by square, and the numbers of each, as rocks.bin has them (build_rocks.py);
- wonders.json: what is in them, the places put there by hand, and which ground and which trees it was made for. It is written last.

It is an output, and not committed. It needs what build_ground.py needs.
"""

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

import ground_env

PROG = "build_wonders.py"
if __name__ == "__main__":
    ground_env.enter(PROG)

import numpy as np  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

import build_rocks  # noqa: E402
import build_trees  # noqa: E402
import fallen  # noqa: E402
import finished  # noqa: E402
import forest_parts  # noqa: E402
import glades  # noqa: E402
import grids  # noqa: E402
import rests  # noqa: E402
import roads  # noqa: E402
import rocks  # noqa: E402
import signposts  # noqa: E402
import some_tiles  # noqa: E402
import stands  # noqa: E402
import wonders  # noqa: E402

CELL = 64.0  # metres along a square of the file
SMALL = 0.7  # metres: what covers less stands right up to the trunks and the stones
AT_TRUNK = 0.42  # the share of the free ground of a tree that is its foot
BEFORE_HOLLOW = 2.6  # metres round a hollow tree that stay free, beside its own room
NEXT = 10  # how many of the trees and stones round a place are looked at
PAST_ROOTS = 0.8  # metres that what is large leaves free between it and the roots of a tree
BEFORE_ROOTS = 7.0  # metres that what is large stays away from a hollow tree with such roots, beside its own room: one goes in between them
LONG = 20.0  # metres: a kind of trunk that lies there and is longer is a wall, never quite straight, with roots as high as a house
ROUND = 128.0  # metres round the pieces that are worked out from where on nothing that stands or lies there is in the way
BY_TILE = 128.0  # metres from a tile up to which a trunk can have a bracket in it, however long it is
STANDS = -0.3  # the "stones" of a glade in which black water stands (scenes/world/ground.gdshader)


class Builder(build_rocks.Builder):
    """As that of the rocks, which says where one can lie; but in the forests too, between what is there."""

    what = "mushrooms, crystals and pieces of ice"

    def __init__(self, world, layout, caves, forests, settings, what_fell, trees, godot="godot", some=None):
        """With the some_tiles.Tiles [some] it knows only what stands and lies in and round those."""
        super().__init__(world, layout, caves, forests, settings)
        self.parts, self.glades = forest_parts.read(world) or forest_parts.Parts([], {}, []), glades.read(world) or glades.Glades([], [], [])
        self.regions = wonders.Regions(settings, self.layout, self.off_coast, self.parts, self.glades)
        self.regions.small_lakes = self.painter.small_lakes
        # The groves that count as settlements in the layout.
        self.grows_in = {place for region in settings["regions"].values() for place in region["grows_in"]}
        unknown = self.grows_in - {place["id"] for place in self.layout.get("settlements", [])}
        if unknown:
            raise stands.SettingsError(f"wonders.json: there is no settlement {', '.join(sorted(unknown))} for \"grows_in\"")
        self.fallen_settings = fallen.read_settings(what_fell)
        with open(trees, encoding="utf-8") as f:
            free = {name: kind["free"] for name, kind in json.load(f)["kinds"].items()}
        far = build_rocks.PIECE * self.tiles.pixel + ROUND
        self.wood = read_wood(world, self.ground["input"], None if some is None else lambda x, z: some.have(x, z, far))
        at, small, large = [np.zeros((0, 2))], [np.zeros(0)], [np.zeros(0)]

        def there(places, nearly, wholly):
            at.append(places)
            small.append(np.broadcast_to(nearly, len(places)))
            large.append(np.broadcast_to(wholly, len(places)))

        if self.wood is not None:
            (names, kind, numbers, _), (fallen_names, fallen_kind, lying, _) = self.wood[:2]
            feet = sorted({name for region in settings["regions"].values() if region["forest"] in self.parts.maps for name in region["feet"]})
            unknown = set(feet) - set(free)
            if unknown:
                raise stands.SettingsError(f"wonders.json: there is no tree {', '.join(sorted(unknown))}, for \"feet\"")
            rooted = np.isin(np.array(names)[kind], feet)
            if rooted.any():
                here = [name for name in feet if name in names and (kind == names.index(name)).any()]
                number = np.array([here.index(name) if name in here else -1 for name in names])[kind[rooted]]
                self.regions.roots = wonders.Roots(roots_of(here, godot), number, *numbers[rooted][:, [0, 2, 3, 4]].T)
            wide = np.array([free[name] for name in names])[kind] * numbers[:, 4]
            there(numbers[~rooted][:, [0, 2]], AT_TRUNK * wide[~rooted], wide[~rooted])
            starts, ends, wide, _ = fallen.lines(fallen_kind, lying, {name: self.fallen_settings["kinds"][name] for name in fallen_names})
            for share in np.linspace(0.0, 1.0, 13):
                there(starts + share * (ends - starts), wide + 0.1, wide + 0.5)
            long = np.flatnonzero(np.array([np.ptp(self.fallen_settings["kinds"][name]["long"]) > LONG for name in fallen_names], bool)[fallen_kind])
            self.fallen_settings["courses"] = courses = courses_of({fallen_names[one]: self.fallen_settings["kinds"][fallen_names[one]]["long"][1] for one in np.unique(fallen_kind[long])}, godot)
            for i in long:
                course = courses[fallen_names[fallen_kind[i]]]
                course = course[course[:, 2] > course[:, 1]]
                middle = wonders.in_world(lying[i], np.column_stack([course[:, 0], np.zeros(len(course)), course[:, 1:3].mean(axis=1)]))
                reach = 0.5 * (course[:, 2] - course[:, 1]) * lying[i, 3]
                there(middle[:, [0, 2]], reach + 0.1, reach + 0.5)
            foot = np.array([self.fallen_settings["kinds"][name]["foot"] for name in fallen_names])[fallen_kind[long]] * lying[long, 3]
            there(starts[long], foot, foot + 0.5)
            hollow = np.array([[one["x"], one["z"], one["wide"], BEFORE_ROOTS if one["kind"] in feet else BEFORE_HOLLOW] for one in self.wood[2]], np.float64).reshape(-1, 4)
            there(hollow[:, :2], hollow[:, 2] + BEFORE_HOLLOW, hollow[:, 2] + hollow[:, 3])
        for circles, wide in circles_of_rocks(world, near=None if some is None else lambda x, z: some.have(x, z, far)):
            there(circles, wide + 0.05, wide + 1.0)
        self.taken = cKDTree(np.concatenate(at)) if sum(len(some) for some in at) else None
        self.nearly, self.wholly = np.concatenate(small), np.concatenate(large)
        self.pools = [glade for glade in self.glades.list if self.glades.grounds[self.glades.number(glade) - 1].get("stones", 0.0) < STANDS]

    def clear(self, number):
        return self.settings["places"][-1 - number]["clear"]

    def can_lie(self, land, x, z, free, in_sea):
        return self.may_stand(land, x, z, free, self.grows_in) & self.is_between(x, z, free) & ~self.in_pool(x, z, free)

    def is_between(self, x, z, free, but=0.0):
        """Where one that covers [free] metres is in no tree, trunk or stone; a large one with room round it. It may be [but] metres in one."""
        good = np.ones(len(x), bool)
        if not len(x):
            return good
        free = np.broadcast_to(free, len(x))
        if self.taken is not None:
            away, which = self.taken.query(np.column_stack([x, z]), k=min(NEXT, self.taken.n))
            away, which = away.reshape(len(x), -1), which.reshape(len(x), -1)
            wide = np.where(free[:, None] < SMALL, self.nearly[which], self.wholly[which])
            good &= (away > wide + free[:, None] - but).all(axis=1)
        if self.regions.roots is not None:
            good &= self.regions.roots.away(x, z) > np.where(free < SMALL, 0.0, PAST_ROOTS) + free - but
        return good

    def in_pool(self, x, z, free):
        """Where one that covers [free] metres reaches into the black water of a glade."""
        found = np.zeros(len(x), bool)
        for glade in self.pools:
            near = np.flatnonzero(np.hypot(x - glade["x"], z - glade["z"]) < 2.5 * glade["size"] * np.sqrt(glade["long"]))
            if len(near):
                found[near] |= glades.outside_of(glade, x[near], z[near]) < np.broadcast_to(free, len(x))[near]
        return found


def roots_of(kinds, godot):
    """How far the foot of those [kinds] of trees reaches, with its roots, in ways that go evenly round: a row for each."""
    with tempfile.TemporaryDirectory() as raw:
        _place_on_wood(godot, ["roots", raw, *kinds], "the roots")
        return np.fromfile(os.path.join(raw, "roots.raw"), "<f4").reshape(len(kinds), -1).astype(np.float64)


def courses_of(lengths, godot):
    """How each of those kinds of long trunks runs, whose [lengths] are given: of places along it x, from where to where it reaches aside, and its top."""
    if not lengths:
        return {}
    with tempfile.TemporaryDirectory() as raw:
        _place_on_wood(godot, ["course", raw, *(str(some) for one in lengths.items() for some in one)], "how a trunk runs")
        return dict(zip(lengths, np.fromfile(os.path.join(raw, "course.raw"), "<f4").reshape(len(lengths), -1, 4).astype(np.float64)))


def _place_on_wood(godot, args, what):
    done = subprocess.run([godot, "--headless", "--path", build_trees.REPO, "-s", "res://tools/worldgen/place_on_wood.gd", "--", *args], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          text=True, errors="replace")
    if done.returncode or "FINISHED" not in done.stdout:
        raise RuntimeError(f"{done.stdout}\nGodot could not find {what}, and exited with {done.returncode}")


def read_wood(world, ground, near=None):
    """The trees that stand on that [ground] and what fell there, each as its kinds, the number of the kind of each, its numbers and which one in the file each is; and the hollow ones. Of all only
    those that are [near](x, z), if that is given. None without trees."""
    folder = os.path.join(world, "trees")
    facts = some_tiles.read_json(os.path.join(folder, "trees.json"))
    if facts is None or facts["ground"] != ground or not facts["count"]:
        return None
    found = []
    for name, about, many in (("trees.bin", facts, build_rocks.TREE_NUMBERS), ("fallen.bin", facts.get("fallen") or {"squares": 0, "kinds": []}, fallen.NUMBERS)):
        squares = some_tiles.Squares.read(os.path.join(folder, name), about["squares"], many)
        which = np.flatnonzero(near(squares.numbers[:, 0], squares.numbers[:, 2])) if near else np.arange(len(squares))
        found.append((about["kinds"], squares.kinds()[which], squares.numbers[which].astype(np.float64), which))
    return (*found, [one for one in facts.get("hollows", []) if near is None or near(np.array([one["x"]]), np.array([one["z"]]))[0]])


def circles_of_rocks(world, what="rocks", settings=None, near=None):
    """What the rocks of build_rocks.py cover, or [what] else was written as they are, of the [settings] given: circles, and how wide each is. Of only those in the squares that are [near](x, z), if
    that is given."""
    facts = some_tiles.read_json(os.path.join(world, what, f"{what}.json"))
    if facts is None:
        return
    squares = some_tiles.Squares.read(os.path.join(world, what, f"{what}.bin"), facts["squares"], rocks.NUMBERS)
    if near:
        squares = squares.only(near(*((squares.table[:, i] + 0.5) * facts["cell"] for i in (0, 1))))
    table, numbers = squares.table, squares.numbers.astype(np.float64)
    about = (settings or rocks.read_settings())["kinds"]
    y, z, w = numbers[:, 5], numbers[:, 6], numbers[:, 7]
    ways = np.arctan2(2.0 * (numbers[:, 4] * z - y * w), 1.0 - 2.0 * (y * y + z * z))
    for _, _, kind, _, first, count in table:
        at, wide = about[facts["kinds"][kind]]["covers"]
        some = np.s_[first:first + count]
        c, s = np.cos(ways[some])[:, None], np.sin(ways[some])[:, None]
        size = numbers[some, 3][:, None]
        circles = np.stack([numbers[some, 0][:, None] + size * (at[:, 0] * c - at[:, 1] * s), numbers[some, 2][:, None] + size * (at[:, 0] * s + at[:, 1] * c)], axis=-1)
        yield circles.reshape(-1, 2), np.repeat(wide * numbers[some, 3], len(at))


def signature(world):
    """Which trees these stand between, and grow on."""
    return finished.signature(os.path.join(world, "trees", "trees.json"))


def _check_trees(world, some, before):
    """Says so when the trees are others than those that the wonders were put between [before], also in other tiles than [some]."""
    now = signature(world)
    if before["trees"] == now:
        return
    since = (some_tiles.read_json(os.path.join(world, "trees", "trees.json")) or {}).get("since", [])
    after = next((i for i, one in enumerate(since) if one["trees"] == before["trees"]), None)
    if after is None:
        raise stands.SettingsError(f"all of the trees were built again since the wonders: run {PROG} without --only")
    more = sorted({tile for one in since[after:] for tile in one["tiles"]} - set(some.names))
    if more:
        raise stands.SettingsError(f"the trees of {', '.join(more)} were built again since the wonders too: add {' '.join(f'--only {tile}' for tile in more)}")


def _brackets(builder, world, godot, some=None):
    """The brackets on the trunks: the names of their kinds, and their numbers; with the some_tiles.Tiles [some] those of what stands and lies in them and right round them."""
    settings = {**builder.settings, "wood": builder.fallen_settings["kinds"], "courses": builder.fallen_settings.get("courses", {})}
    wood = []
    for names, kind, numbers, which in builder.wood[:2] if builder.wood is not None else ():
        here = some.have(numbers[:, 0], numbers[:, 2], BY_TILE) if some is not None else np.ones(len(kind), bool)
        wood.append((names, kind[here], numbers[here], which[here]))
    kinds, sizes, looks = wonders.tries(settings, builder.regions, [one[:3] for one in wood]) if wood else ([], np.zeros(0), np.zeros((0, wonders.OF_WOOD)))
    if not kinds:
        return [], np.zeros((0, rocks.NUMBERS))
    # Godot knows each by its number in the file.
    of = looks[:, :2].astype(int)
    looks[:, 1] = [wood[is_fallen][3][number] for is_fallen, number in of]
    with tempfile.TemporaryDirectory() as raw:
        with open(os.path.join(raw, "tries.raw"), "wb") as f:
            f.write(looks.astype("<f4").tobytes())
        _place_on_wood(godot, [world, raw], "the bark")
        found = np.fromfile(os.path.join(raw, "found.raw"), "<f4").reshape(-1, 6).astype(np.float64)
    good = np.abs(found).sum(axis=1) > 0.0
    return [kind for kind, is_good in zip(kinds, good) if is_good], wonders.on_wood(kinds, sizes[good], found[good], settings, looks[good, -1])


def build(world, layout, caves, forests, jobs, what, what_fell, godot, only=None):
    start = time.perf_counter()

    def say(text):
        print(f"{time.perf_counter() - start:6.0f} s  {text}", flush=True)

    some, before = some_tiles.of(only, world, "wonders/wonders.json", "wonders", PROG)
    if some is not None:
        _check_trees(world, some, before)
    settings = wonders.read_settings(what)
    builder = Builder(world, layout, caves, forests, settings, what_fell, forests, godot, some)
    pixel = builder.tiles.pixel

    def land_at(x, z):
        return builder.land(grids.Grid(round(x / pixel) * pixel - 64.0, round(z / pixel) * pixel - 64.0, pixel, round(128.0 / pixel) + 1))

    def is_built(x, z):
        return not np.isnan(builder.tiles.read(grids.Grid(round(x / pixel) * pixel - 64.0, round(z / pixel) * pixel - 64.0, pixel, round(128.0 / pixel) + 1))).any()

    if not np.isnan(builder.tiles.read(grids.Grid(-builder.tiles.size / 2, -builder.tiles.size / 2, builder.tiles.side / 2, 2 * builder.tiles.across + 1))).all():
        # In a part of the world there are only those that are on it.
        settings["places"] = [place for place in settings["places"] if is_built(*place["pieces"][0]["at"])]
    # Those that are so far off that they are in no one's way are not looked at.
    def near(x, z):
        return some is None or some.have(x, z, build_rocks.PIECE * pixel)

    builder.landmarks = wonders.places(settings, land_at, builder.can_lie, near=near)
    of_roads = signposts.Roads(roads.read(os.path.join(world, "ground")), builder.layout)
    by_hand = signposts.by_hand(settings, of_roads)
    signs = [says for _, says in by_hand]
    dry = [{"id": place["id"], "at": piece["at"]} for place in settings["places"] for piece in place["pieces"] if piece["opens"] == "dry"]
    resting = rests.known(settings["places"])
    for place, piece, says in signposts.at_forks(builder, settings, of_roads, land_at, near, is_built, [piece["at"] for piece, _ in by_hand]):
        settings["places"].append(place)
        builder.landmarks.append((-len(settings["places"]), (0, 0), [piece]))
        signs.append(says)
    say(f"{len(signs)} signpost trees, with {sum(len(one['arms']) for one in signs)} names")
    out = os.path.join(world, "wonders")
    names = list(settings["kinds"])
    kinds, numbers = build_rocks.everything(builder, jobs, say, some)
    of_wood, brackets = _brackets(builder, world, godot, some)
    say(f"{len(of_wood)} brackets on trunks")
    kinds, numbers = np.concatenate([kinds, np.array([names.index(kind) for kind in of_wood], np.int64)]), np.concatenate([numbers, brackets])
    squares = some_tiles.Squares(*some_tiles.in_order(kinds, numbers, np.zeros(len(kinds), np.int64), CELL))
    if some is not None:
        squares = some_tiles.put_in(some, squares, os.path.join(out, "wonders.bin"), before, names, CELL, "wonders", PROG)
    else:
        shutil.rmtree(out, ignore_errors=True)
        os.makedirs(out)
    seen = []
    for place in settings["places"]:
        if place.get("left_out") or place.get("is_sign"):
            continue
        at = place["pieces"][0]["at"]
        seen.append({"id": place["id"], "name": place["name"], **({"why": place["why"]} if place["why"] else {}), **({"guards": place["guards"], "strikes": place["ring"]} if place["ring"] else {}), "kind": place["pieces"][0]["kind"], "at": at, "from": place["from"],
                     "look": round(float(np.degrees(np.arctan2(at[0] - place["from"][0], place["from"][1] - at[1]))) % 360.0, 1)})
    if some is not None:
        seen, signs, dry, resting = (some_tiles.listed_in(some, now, before.get(what, [])) for what, now in (("landmarks", seen), ("signs", signs), ("dry", dry), ("rests", resting)))
    squares.write(os.path.join(out, "wonders.bin"))
    with open(os.path.join(out, "wonders.json"), "w", encoding="utf-8") as f:
        json.dump({"ground": builder.ground["input"], "trees": signature(world), "cell": CELL, "count": len(squares), "squares": len(squares.table), "kinds": names, "landmarks": seen, "signs": signs, "dry": dry, "rests": resting}, f, indent=1)
        f.write("\n")
    say(f"written to {out}{f', those of {some} anew' if some else ''}: {len(squares)} in {len(np.unique(squares.table[:, :2], axis=0))} squares, {os.path.getsize(os.path.join(out, 'wonders.bin')) / 1e6:.1f} MB")
    return 0


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Puts the mushrooms, the crystals and the ice on the built ground.")
    parser.add_argument("--world", default=os.path.join(build_trees.REPO, "world_build"), help="where the ground is built; they go in its wonders/")
    parser.add_argument("--layout", default=os.path.join(build_trees.WORLD_DATA, "layout.json"), help="the layout, with its settlements")
    parser.add_argument("--caves", default=os.path.join(build_trees.WORLD_DATA, "caves.json"))
    parser.add_argument("--forests", default=stands.SETTINGS, help="which forests have trees")
    parser.add_argument("--fallen", default=fallen.SETTINGS, help="which dead wood there is")
    parser.add_argument("--wonders", default=wonders.SETTINGS, help="what there is, where")
    some_tiles.add_to(parser)
    parser.add_argument("--jobs", type=int, default=min(8, os.cpu_count()), help="how many pieces of the continent at once (default 8)")
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    try:
        return build(os.path.abspath(args.world), args.layout, args.caves, args.forests, args.jobs, args.wonders, args.fallen, args.godot, args.only)
    except (stands.SettingsError, RuntimeError) as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 2
    except (OSError, KeyError, ValueError) as error:
        print(f"{PROG}: no whole ground in {args.world} (run build_ground.py and build_trees.py first): {error!r}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

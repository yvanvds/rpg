#!/usr/bin/env python3
"""The dice of what stands on the common land of a town (#607; docs/design/plots.md, "Each thing keeps its look"): each thing, edge, path, piece of ground, patch and deck of data/world/towns/ has "dice" of its own,
as those of data/plots/ have (tools/plots/plot_dice.gd), so nothing that is added, moved or removed beside it changes how it looks.

    tools/worldgen/town_dice.py --number                     # writes dice for what has none yet, which changes no look
    tools/worldgen/town_dice.py --number --only goldthorpe
    tools/worldgen/town_dice.py                              # only says how many have none

They are a number, or what stood there before #607 had: ["goldthorpe_common_3", 2, 17], with the name of the piece of common land that it was in, what PlotBuilder had counted up to there, and how far its
stream of chance had got. What was made of a street, a green or the gate of a plot then has such a list there as well, and what is new has a number by its id, which needs no writing down.
"""

import argparse
import copy
import glob
import json
import os
import re
import sys
import zlib

FOLDER = os.path.join(os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")), "data", "world", "towns")
PROG = "town_dice.py"
LEAST, MOST = 1000, 1000000  # as in plot_dice.gd
KEYS = ("decks", "edges", "paths", "ground", "patches", "things")  # a tree has none


def by(what):
    """The number for [what], in words."""
    return LEAST + zlib.crc32(what.encode()) % (MOST - LEAST)


def is_dice(dice):
    """Whether these can be dice: a number, or those of before."""
    def is_number(one, least, most):
        return isinstance(one, int) and not isinstance(one, bool) and least <= one < most

    if isinstance(dice, list):
        return len(dice) >= 3 and isinstance(dice[0], str) and is_number(dice[1], 0, LEAST) and all(is_number(one, 0, 2 ** 31) for one in dice[2:])
    return is_number(dice, LEAST, MOST)


def all_in(about):
    """All in a town's file that has dice, in its order: [(where that is in the file, what it is and where it stands, the description itself)]. What stands on something is where that is."""
    found = []

    def add(path, called, one):
        at = one.get("at", one.get("line", one.get("around", [[0.0, 0.0]])))
        at = at[0] if isinstance(at[0], list) else at
        called += f" {at[0]:.3f} {at[1]:.3f}"
        if "groups" in one:
            for i, group in enumerate(one["groups"]):
                add((*path, "groups", i), f"{called} group", group)
        else:
            found.append((path, called, one))
        for key in ("gates", "bears"):
            for i, other in enumerate(one.get(key, [])):
                add((*path, key, i), f"{called} {key} {other.get('thing', '')}", other)

    for key in KEYS:
        for i, one in enumerate(about.get(key, [])):
            add((key, i), f"{key} {one.get('thing', one.get('kind', one.get('plant', one.get('of', ''))))}", one)
    return found


def numbered(about):
    """The same with dice for all in it. What has none in the file gets a number by what it is and where: what is added beside it leaves it as it is, but it changes when it is moved itself, until the number
    is in the file."""
    about = copy.deepcopy(about)
    used = {one["dice"] for *_, one in all_in(about) if isinstance(one.get("dice"), int)}
    for _, called, one in all_in(about):
        if "dice" not in one:
            number = by(called)
            while number in used:
                number += 1
            used.add(number)
            one["dice"] = number
    return about


def missing_in(about):
    """{where in the file: the number} of what has no dice there."""
    return {path: after["dice"] for (path, _, before), (_, _, after) in zip(all_in(about), all_in(numbered(about))) if "dice" not in before}


def wrong_in(about):
    """What is wrong with the dice of a town's file, in words."""
    found, of = [], {}
    for path, _, one in all_in(about):
        where = "/".join(map(str, path))
        if "dice" not in one:
            continue
        if not is_dice(one["dice"]):
            found.append(f"{where}: \"dice\" are a number from {LEAST} to {MOST - 1}, or a list from before #607")
            continue
        # What made nothing of its own didn't count before, so a piece of ground may have the same list as its neighbour.
        if isinstance(one["dice"], int) or path[0] == "things":
            dice = json.dumps(one["dice"])
            if dice in of:
                found.append(f"{of[dice]} and {where} have the same dice, {dice}: take them out of the one that was copied")
            of[dice] = where
    for key in ("streets", "greens", "plots", "houses"):
        for one in about.get(key, []):
            if "dice" in one and not (isinstance(one["dice"], list) and all(map(is_dice, one["dice"])) if key == "streets" else is_dice(one["dice"])):
                found.append(f"{key}: {one.get('id', one.get('house'))}: \"dice\" are those of before #607{', one for each piece of the street' if key == 'streets' else ''}")
    return found


def written_in(text, dice):
    """The [text] of a town's file with those [dice], by where in the file, each at the end of its description. All else stays as somebody wrote it."""
    puts, on = [], []
    last = None
    for mark in re.finditer(r'"(?:[^"\\]|\\.)*"|[{}\[\],:]', text):
        what = mark.group()
        if what in "{[":
            path = (*on[-1][1], on[-1][2]) if on else ()
            on.append([what, path, 0])
        elif what in "}]":
            _, path, _ = on.pop()
            if what == "}" and path in dice:
                puts.append((len(text[:mark.start()].rstrip()), f", \"dice\": {json.dumps(dice[path])}"))
        elif what == "," and on[-1][0] == "[":
            on[-1][2] += 1
        elif what == ":":
            on[-1][2] = last
        elif what[0] == '"':
            last = json.loads(what)
    for at, put in reversed(puts):
        text = text[:at] + put + text[at:]
    return text


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Writes dice for what has none yet on the common land of the towns.")
    parser.add_argument("--number", action="store_true", help="write them in the files")
    parser.add_argument("--only", action="append", default=[], metavar="TOWN", help="only this town; more than once for more")
    parser.add_argument("--towns", default=FOLDER, help=argparse.SUPPRESS)
    args = parser.parse_args()
    paths = {os.path.basename(path)[:-5]: path for path in sorted(glob.glob(os.path.join(args.towns, "*.json")))}
    if set(args.only) - set(paths):
        print(f"{PROG}: there is no town {', '.join(sorted(set(args.only) - set(paths)))} in {args.towns}", file=sys.stderr)
        return 2
    is_wrong = False
    for id in args.only or paths:
        with open(paths[id], encoding="utf-8", newline="") as f:
            text = f.read()
        about = json.loads(text)
        problems = wrong_in(about)
        for problem in problems:
            print(f"{PROG}: {id}: {problem}", file=sys.stderr)
        is_wrong |= bool(problems)
        dice = missing_in(about)
        if args.number and dice and not problems:
            with open(paths[id], "w", encoding="utf-8", newline="") as f:
                f.write(written_in(text, dice))
        print(f"{id}: {len(dice)} {'got dice' if args.number and not problems else 'have no dice yet'}")
    return 1 if is_wrong else 0


if __name__ == "__main__":
    sys.exit(main())

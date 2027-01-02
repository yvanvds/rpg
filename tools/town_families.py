#!/usr/bin/env python3
"""Counts the couples of the towns, to see how mixed the families are (#601; docs/design/towns.md, "Who lives together").

    tools/town_families.py                     # every town of data/towns/, and all together
    tools/town_families.py honeywell reedby    # only these, and these together
    tools/town_families.py --folder DIR        # the town files of another folder

A couple is two people who name each other as "partner". Each number is "living + gone": couples of whom both live there, and couples of whom one or both died or left.
Somebody who is gone is counted as old as they would be now: their age, and the years since.

It only tells. However the mix is, the exit code is 0: a quota would make the towns alike. It is 1 when a file can't be read.
What is wrong in a file is said by scripts/world/town_records.gd, in tests/test_town_records.gd.
"""

import argparse
import json
import sys
from pathlib import Path

FOLDER = Path(__file__).resolve().parent.parent / "data/towns"
# The groups of "Who lives together": the name, and the largest gap in it.
GAPS = [("gap of 0 to 4 years", 4), ("gap of 5 to 10 years", 10), ("gap of 11 to 19 years", 19), ("gap of 20 years or more", None)]
LISTED_OVER = 10
ROWS = ["couples", "of two women", "of two men", "with somebody who is they", "of a woman and a man", "of two peoples",
        *(name for name, _ in GAPS), "the woman is older", "the man is older", "a woman and a man, same age"]


def couples_of(town):
    """Each couple once, as (the older, the younger). Each person has "now", how old they are or would be."""
    people = {}
    for household in town["households"]:
        for person in household["people"] + household["gone"]:
            people[person["id"]] = {**person, "now": person["age"] + person.get("years_ago", 0)}
    found = []
    for one in people.values():
        other = people.get(one.get("partner"))
        if other and other.get("partner") == one["id"] and one["id"] < other["id"]:
            found.append(tuple(sorted((one, other), key=lambda person: -person["now"])))
    return found


def peoples(person):
    return {person["race"], person.get("half", person["race"])}


def is_gone(couple):
    return any("how" in person for person in couple)


def gap(couple):
    return couple[0]["now"] - couple[1]["now"]


def rows_of(couple):
    """The rows in which a couple counts."""
    older, younger = couple
    rows = ["couples", next(name for name, most in GAPS if most is None or gap(couple) <= most)]
    who = {older["pronouns"], younger["pronouns"]}
    if "they" in who:
        rows.append("with somebody who is they")
    elif who == {"she"}:
        rows.append("of two women")
    elif who == {"he"}:
        rows.append("of two men")
    else:
        rows.append("of a woman and a man")
        if gap(couple) == 0:
            rows.append("a woman and a man, same age")
        else:
            rows.append("the woman is older" if older["pronouns"] == "she" else "the man is older")
    if peoples(older) != peoples(younger):
        rows.append("of two peoples")
    return rows


def count(couples):
    """{row: [living, gone]}"""
    counted = {row: [0, 0] for row in ROWS}
    for couple in couples:
        for row in rows_of(couple):
            counted[row][is_gone(couple)] += 1
    return counted


def told(person):
    race = person["race"] + (f" and {person['half']}" if "half" in person else "")
    gone = f", {person['how']} {person['years_ago']} years ago" if "how" in person else ""
    return f"{person['name']} ({person['now']}, {race}{gone})"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("towns", nargs="*", metavar="TOWN", help="the id of a town (default: all)")
    parser.add_argument("--folder", type=Path, default=FOLDER)
    asked = parser.parse_args()
    ids = list(dict.fromkeys(asked.towns)) or sorted(path.stem for path in asked.folder.glob("*.json"))
    towns = {}
    for name in ids:
        path = asked.folder / f"{name}.json"
        try:
            towns[name] = couples_of(json.loads(path.read_text(encoding="utf-8")))
            count(towns[name])
        except (OSError, ValueError, KeyError, TypeError) as error:
            sys.exit(f"town_families.py: {path} can't be read: {error!r}")

    every = [couple for couples in towns.values() for couple in couples]
    columns = {**towns, "together": every}
    counts = {name: count(couples) for name, couples in columns.items()}
    print("Couples: living + with somebody who is gone\n")
    print(" " * 28 + "".join(f"{name:>14}" for name in columns))
    for row in ROWS:
        print(f"{row:<28}" + "".join(f"{f'{living} + {gone}':>14}" for living, gone in (counts[name][row] for name in columns)))

    print(f"\nMore than {LISTED_OVER} years between them (of a long-lived people the stage of life counts, not the years):")
    far = [(name, couple) for name, couples in towns.items() for couple in couples if gap(couple) > LISTED_OVER]
    for name, couple in far:
        print(f"  {name}: {told(couple[0])} and {told(couple[1])}: {gap(couple)} years")
    if not far:
        print("  none")


if __name__ == "__main__":
    main()

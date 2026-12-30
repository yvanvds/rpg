"""The resting places by the roads (#465; docs/design/world-building.md, "The resting places"): where they are, for wonders.py, which puts there what stands at them, and paint.py and build_meadows.py,
which keep their trodden ground bare. It needs numpy.

data/world/resting_places.json lists them. Each "lies" at x, z and looks so many degrees, as the places of wonders.json do: that is the way in which one looks who comes from the road. "trodden" is how
many metres round its middle people have trodden the ground. Its "pieces" are the kinds of tools/rest_shapes.gd, each with its "at", metres to the right and ahead of the middle, and its "way"; 0 has the
front of a bed bush and a kettle gourd towards the road. A kettle gourd says in "boils" whether it does that "gently", as they do, or "over".
"""

import json
import os

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
FILE = "resting_places.json"
FOLDER = os.path.join(HERE, "..", "..", "data", "world")
REST = {"id", "name", "why", "lies", "trodden", "pieces"}
PIECE = {"kind", "at", "way", "size", "boils"}
# How the kinds begin that move, and which the game has to know (scripts/world/rest_plant.gd).
ALIVE = ("bed_bush_", "kettle_gourd_", "wind_thistle_", "failed_hedge_", "failed_lamp", "failed_label", "failed_gate")
GOURD = "kettle_gourd_"
# The kinds of the Nearly Garden (#466) with plates of brass, and how many each has.
PLATES = {"failed_label": 1, "failed_gate": 2}
BOILS = ("gently", "over")
SEEN_FROM = 9.0  # metres from its middle from where one looks at it
KEEPS_OFF = 1.0  # metres round the trodden ground in which nothing else of the wonders is


def read(folder=FOLDER):
    """Those that the resting_places.json in [folder] lists; none when there is no such file."""
    path = os.path.join(folder, FILE)
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8") as f:
        found = json.load(f)["places"]
    for rest in found:
        if set(rest) != REST:
            raise ValueError(f"{FILE}: {rest.get('id')} needs {', '.join(sorted(REST))}, and nothing more")
        for piece in rest["pieces"]:
            if not {"kind", "at"} <= set(piece) <= PIECE:
                raise ValueError(f"{FILE}: a piece of {rest['id']} needs a kind and an at, and can have {', '.join(sorted(PIECE - {'kind', 'at'}))}")
    return found


def places(folder=FOLDER):
    """Each as a place of wonders.json, with how far its ground is "trodden"."""
    return [{"id": rest["id"], "name": rest["name"], "why": rest["why"], "from": [0.0, -SEEN_FROM], "lies": rest["lies"], "clear": rest["trodden"] + KEEPS_OFF, "seed": 46501 + number, "cover": "snowy",
             "pieces": [dict(piece) for piece in rest["pieces"]], "trodden": rest["trodden"]} for number, rest in enumerate(read(folder))]


def rings(folder=FOLDER):
    """x, z and how far the ground is trodden, of each: as guards.rings()."""
    return np.array([[*rest["lies"][:2], rest["trodden"]] for rest in read(folder)], np.float64).reshape(-1, 3)


def known(places_):
    """What the game has to know of what moves there, of the [places_] of wonders.py that are not left out: also of what stands somewhere else, as in the Nearly Garden (#466)."""
    found = []
    for place in places_:
        alive = [{"kind": piece["kind"], "at": piece["at"], **({"boils": piece["boils"]} if piece["kind"].startswith(GOURD) else {}), **({"says": piece["says"]} if piece["kind"] in PLATES else {})} for piece in place["pieces"] if piece["kind"].startswith(ALIVE)]
        if not place.get("left_out") and (alive or place.get("trodden")):
            found.append({"id": place["id"], "at": place["lies"][:2] if place.get("lies") else place["pieces"][0]["at"], "ring": place.get("trodden", 0.0), "pieces": alive})
    return found

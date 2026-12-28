"""The settlements of the world's layout (#381; docs/design/world-building.md,
"The settlements"): the cities, towns, camps and groves under "settlements" in
data/world/layout.json. They are places on paper: nothing of the ground, the water
or the biomes depends on them, so build_ground.py erodes nothing again for them.

check() finds what is wrong with them in the layout itself, check_places() what
is wrong with where they lie on the built map. Every problem is one line that names
the settlement.
"""

import json
import math

import numpy as np

import layout as layouts

KINDS = ["city", "town", "camp", "grove"]
PEOPLES = ["human", "elf", "dwarf", "gnome", "goblin", "dryad", "fairy"]
FIELDS = {"id": "text", "name": "text", "kind": "text", "at": "point", "people": "list", "others": "list", "why": "text"}
# "water": where its water is, and so many metres round that; its houses keep off, and what grows by the water does stand there (#443).
OPTIONAL = {"underground": "yes or no", "water": "place"}
# A tribe has several camps, of which it lives in one.
CAMP_FIELDS = {"tribe": "text", "in_use": "yes or no"}
# How much of a footprint may be under water: a harbour has some, but its middle is dry.
MOST_WATER = 0.5


def label(settlement):
    return f"settlement \"{settlement.get('id', '?')}\""


def check(layout, problems):
    """Adds what is wrong with the settlements of a layout that can be told without the
    map. The rest of the layout is known to be right."""
    fixed = {point["id"]: point["at"] for point in layout["fixed_points"]}
    seen = {feature["id"] for feature in layout["features"]}
    good = []
    for settlement in layout.get("settlements", []):
        if not isinstance(settlement, dict):
            problems.append(f"world: {settlement!r} must be an object")
            continue
        count, name = len(problems), settlement.get("id")
        if not isinstance(name, str) or not layouts.ID.fullmatch(name):
            problems.append(f"{label(settlement)}: \"id\" must be lowercase letters, digits and _")
        elif name in seen:
            problems.append(f"{label(settlement)}: the id is used twice")
        elif name in fixed and fixed[name] != settlement.get("at"):
            problems.append(f"{label(settlement)}: it must be at ({fixed[name][0]:g}, {fixed[name][1]:g}), as the fixed point with its id")
        else:
            seen.add(name)
        _check_one(settlement, layout["size"] / 2, problems)
        if len(problems) == count:
            good.append(settlement)
    for i, one in enumerate(good):
        problems += [f"{label(one)}: it overlaps {label(other)}" for other in good[:i] if overlap(one, other)]


def _check_one(settlement, half, problems):
    where, kind = label(settlement), settlement.get("kind")
    if kind not in KINDS:
        problems.append(f"{where}: unknown kind {json.dumps(kind)} (one of {', '.join(KINDS)})")
        return
    if ("outline" in settlement) == ("radius" in settlement):
        problems.append(f"{where}: it needs either a \"radius\" or an \"outline\"")
        return
    shape = {"outline": "outline"} if "outline" in settlement else {"radius": "positive"}
    required = FIELDS | shape | (CAMP_FIELDS if kind == "camp" else {})
    if not layouts._check_fields(settlement, where, required, OPTIONAL, problems):
        return
    people = settlement["people"] + settlement["others"]
    for one in people:
        if one not in PEOPLES:
            problems.append(f"{where}: unknown people {json.dumps(one)} (one of {', '.join(PEOPLES)})")
        elif people.count(one) > 1:
            problems.append(f"{where}: \"{one}\" is in its peoples twice")
            break
    if not settlement["people"]:
        problems.append(f"{where}: \"people\" must name one people or more")
    if "outline" in settlement and not inside(settlement["at"], settlement["outline"]):
        problems.append(f"{where}: its \"at\" must lie inside its \"outline\"")
    if "water" in settlement and not reaches(settlement, settlement["water"]):
        problems.append(f"{where}: its \"water\" must reach into its footprint")
    x0, z0, x1, z1 = bounds(settlement)
    layouts._check_inside(where, [(x0, z0), (x1, z1)], half, problems)


# -- Footprints ------------------------------------------------------------


def bounds(settlement):
    """(least x, least z, greatest x, greatest z) of its footprint."""
    if "outline" in settlement:
        xs, zs = zip(*settlement["outline"])
        return min(xs), min(zs), max(xs), max(zs)
    (x, z), r = settlement["at"], settlement["radius"]
    return x - r, z - r, x + r, z + r


def reaches(settlement, circle):
    """Whether a [circle], x, z and how far round that, has ground in common with its footprint."""
    if "outline" not in settlement:
        return math.dist(settlement["at"], circle[:2]) < settlement["radius"] + circle[2]
    return inside(circle[:2], settlement["outline"]) or any(_to_side(circle[:2], a, b) < circle[2] for a, b in sides(settlement["outline"]))


def by_water(layout, x, z):
    """Which places are round the "water" of one of the settlements, where no house comes and plants stand."""
    found = np.zeros(np.shape(x), bool)
    for settlement in layout.get("settlements", []):
        if "water" in settlement:
            at_x, at_z, reach = settlement["water"]
            found |= np.hypot(x - at_x, z - at_z) < reach
    return found


def sides(outline):
    return list(zip(outline, outline[1:] + outline[:1]))


def inside(point, outline):
    """Whether [x, z], numbers or arrays of them, is inside an outline."""
    (x, z), found = point, False
    for (ax, az), (bx, bz) in sides(outline):
        if az != bz:
            found = found ^ (((az > z) != (bz > z)) & (x < (bx - ax) * (z - az) / (bz - az) + ax))
    return found


def _to_side(point, a, b):
    """Metres from a point to the line from a to b."""
    dx, dz = b[0] - a[0], b[1] - a[1]
    length = dx * dx + dz * dz
    t = min(max(((point[0] - a[0]) * dx + (point[1] - a[1]) * dz) / length, 0.0), 1.0) if length else 0.0
    return math.hypot(point[0] - a[0] - t * dx, point[1] - a[1] - t * dz)


def _cross(a, b, c, d):
    """Whether the line from a to b crosses that from c to d."""
    def turn(p, q, r):
        return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])

    return turn(a, b, c) * turn(a, b, d) < 0 and turn(c, d, a) * turn(c, d, b) < 0


def overlap(one, other):
    """Whether two footprints have ground in common."""
    if "outline" not in one:
        one, other = other, one
    if "outline" not in one:
        return math.dist(one["at"], other["at"]) < one["radius"] + other["radius"]
    outline = one["outline"]
    if "outline" not in other:
        return inside(other["at"], outline) or any(_to_side(other["at"], a, b) < other["radius"] for a, b in sides(outline))
    return any(_cross(a, b, c, d) for a, b in sides(outline) for c, d in sides(other["outline"])) \
        or inside(one["at"], other["outline"]) or inside(other["at"], outline)


def covered(world, settlement):
    """The pixels of its footprint, as a mask of the map; at least the one in its middle."""
    if "outline" in settlement:
        mask = inside((world.x, world.z), settlement["outline"])
    else:
        mask = (world.x - settlement["at"][0]) ** 2 + (world.z - settlement["at"][1]) ** 2 <= settlement["radius"] ** 2
    mask[world.cell_of(settlement["at"])] = True
    return mask


# -- On the map ------------------------------------------------------------


def check_places(world):
    """Raises a LayoutError when a settlement of a built terrain.World lies in water or outside the land."""
    problems = []
    for settlement in world.layout.get("settlements", []):
        cell = world.cell_of(settlement["at"])
        place = f"({settlement['at'][0]:g}, {settlement['at'][1]:g})"
        if not world.land[cell]:
            problems.append(f"{label(settlement)}: {place} is outside the land, in the sea")
        elif world.water_kind[cell]:
            river = next((r.feature for r in world.rivers if world.covers[r.feature["id"]][cell]), None)
            water = layouts.label(river or world.lakes[world.water[cell] - 1])
            problems.append(f"{label(settlement)}: {place} is under water, in {water}")
        else:
            wet = float((world.water_kind[covered(world, settlement)] > 0).mean())
            if wet > MOST_WATER:
                problems.append(f"{label(settlement)}: {100 * wet:.0f}% of its footprint is under water")
    if problems:
        raise layouts.LayoutError(problems)

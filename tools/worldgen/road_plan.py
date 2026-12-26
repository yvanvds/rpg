"""What the layout says of the roads (#382; docs/design/world-building.md, "The roads"): "roads" in
data/world/layout.json. The land decides where nearly all of them run (roads.py); an entry here says only
what the land cannot tell: that there is a road "between" two settlements, which points it goes "through",
or that there is "never" one that goes straight from the one to the other. "never" with a single settlement
means that no road goes there at all.

check() finds what is wrong with them. Every problem is one line that names the road.
"""

import layout as layouts

FIELDS = {"between": "list"}
OPTIONAL = {"through": "list", "never": "yes or no", "about": "text"}


def label(road):
    between = road.get("between")
    return f"road \"{' - '.join(str(end) for end in between) if isinstance(between, list) else '?'}\""


def check(layout, problems):
    """Adds what is wrong with the roads of a layout, the rest of which is known to be right."""
    known, seen = {settlement["id"]: settlement for settlement in layout.get("settlements", [])}, set()
    alone = {tuple(road["between"]) for road in layout.get("roads", []) if isinstance(road, dict) and isinstance(road.get("between"), list)
             and len(road["between"]) == 1 and all(isinstance(end, str) for end in road["between"])}
    for road in layout.get("roads", []):
        if not isinstance(road, dict):
            problems.append(f"world: {road!r} must be an object")
            continue
        where = label(road)
        if not layouts._check_fields(road, where, FIELDS, OPTIONAL, problems):
            continue
        ends = road["between"]
        fits = len(ends) == 2 or len(ends) == 1 and road.get("never")
        if not fits or not all(isinstance(end, str) for end in ends) or len(set(ends)) < len(ends):
            problems.append(f"{where}: \"between\" must be the ids of two settlements, or of one that \"never\" has a road")
            continue
        for end in ends:
            if end not in known:
                problems.append(f"{where}: there is no settlement \"{end}\"")
            elif not road.get("never") and "fairy" in known[end]["people"] and known[end]["kind"] == "grove":
                problems.append(f"{where}: no road goes to a grove of fairies")
        if tuple(sorted(ends)) in seen:
            problems.append(f"{where}: it is there twice")
        elif not road.get("never") and any((end,) in alone for end in ends):
            problems.append(f"{where}: no road goes to one of them, by another entry")
        seen.add(tuple(sorted(ends)))
        points = road.get("through", [])
        if road.get("never") and points:
            problems.append(f"{where}: a road that is \"never\" there goes \"through\" nothing")
        if not all(layouts._is_point(point) for point in points):
            problems.append(f"{where}: \"through\" must be a list of points [x, z]")
        else:
            layouts._check_inside(where, points, layout["size"] / 2, problems)

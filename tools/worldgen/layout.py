"""The world's layout spec: loads and checks data/world/layout.json. The
format is described in docs/design/world-building.md ("The layout spec").

It is standard library only. Every problem is one line that names the feature
or fixed point it is in; load() raises them all at once, as a LayoutError.
What the settlements must be is in settlements.py, and the roads in road_plan.py.
"""

import json
import math
import re

# Every type of feature: its required fields and its optional ones, by kind.
# AREA types also take either "outline" or "center" and "radius".
TYPES = {
    "coast": {"height": "positive"},
    "mountains": {"line": "line", "width": "positive", "height": "positive"},
    "hills": {"height": "positive"},
    "flatland": {},
    "desert": {},
    "forest": {},
    "marsh": {"height": "number"},
    "lake": {"depth": "positive"},
    "pass": {"line": "line", "width": "positive", "height": "number"},
    "river": {"source": "point"},
}
OPTIONAL = {"river": {"course": "course", "valley": "positive", "ships_from": "point", "ship_width": "widths",
                      "joins": "text", "arm_of": "text", "share": "share"}}
AREAS = ("coast", "hills", "flatland", "desert", "forest", "marsh", "lake")
WORLD_FIELDS = {"size": "positive", "sea_level": "number", "seed": "integer", "rock_above": "number",
                "snow_above": "number", "fixed_points": "list", "features": "list"}
WORLD_OPTIONAL = {"settlements": "list", "roads": "list"}
ID = re.compile(r"[a-z][a-z0-9_]*")
# The points a line, an outline and a course have at least.
LEAST = {"line": 2, "outline": 3, "course": 2}


class LayoutError(Exception):
    """What is wrong with a layout, one line each in [problems]."""

    def __init__(self, problems):
        super().__init__("\n".join(problems))
        self.problems = problems


def label(entry):
    """How a message names a feature or a fixed point."""
    return f"{entry.get('type', 'fixed point')} \"{entry.get('id', '?')}\""


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            layout = json.load(f)
    except OSError as error:
        raise LayoutError([f"cannot read it: {error.strerror}"]) from error
    except ValueError as error:
        raise LayoutError([f"not valid JSON: {error}"]) from error
    problems = check(layout)
    if problems:
        raise LayoutError(problems)
    # By id, so that nothing can depend on the order in the file.
    layout["features"].sort(key=lambda feature: feature["id"])
    layout["fixed_points"].sort(key=lambda point: point["id"])
    layout.get("settlements", []).sort(key=lambda settlement: settlement["id"])
    return layout


def of_type(layout, *types):
    return [feature for feature in layout["features"] if feature["type"] in types]


def bounds(feature):
    """(least x, least z, greatest x, greatest z) of a feature's shape, or
    None when it has none (a river without a course)."""
    if "center" in feature:
        (x, z), r = feature["center"], feature["radius"]
        return x - r, z - r, x + r, z + r
    points = feature.get("outline") or feature.get("line") or feature.get("course")
    if not points:
        return None
    xs, zs = [p[0] for p in points], [p[1] for p in points]
    return min(xs), min(zs), max(xs), max(zs)


def _is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def _is_point(value, length=2):
    return isinstance(value, list) and len(value) == length and all(_is_number(v) for v in value)


def _fault(value, kind):
    """What a value of [kind] should have been, or "" when it is one."""
    if kind == "number":
        return "" if _is_number(value) else "a number"
    if kind == "positive":
        return "" if _is_number(value) and value > 0 else "a number above 0"
    if kind == "integer":
        return "" if isinstance(value, int) and not isinstance(value, bool) else "a whole number"
    if kind == "list":
        return "" if isinstance(value, list) else "a list"
    if kind == "yes or no":
        return "" if isinstance(value, bool) else "true or false"
    if kind == "text":
        return "" if isinstance(value, str) and value else "a text"
    if kind == "point":
        return "" if _is_point(value) else "a point [x, z]"
    if kind == "place":
        return "" if _is_point(value, 3) and value[2] > 0 else "a place [x, z, metres round it]"
    if kind == "share":
        return "" if _is_number(value) and 0 < value < 1 else "a number between 0 and 1"
    if kind == "widths":
        return "" if _is_point(value) and 0 < value[0] <= value[1] else "two widths in metres, the second at least the first"
    length, point = (3, "[x, z, height]") if kind == "course" else (2, "[x, z]")
    good = isinstance(value, list) and len(value) >= LEAST[kind] and all(_is_point(p, length) for p in value)
    return "" if good else f"a list of {LEAST[kind]} or more points {point}"


def _check_fields(entry, where, required, optional, problems):
    """Reports missing, wrong and unknown fields; returns whether all is well."""
    count = len(problems)
    for field, kind in {**required, **optional}.items():
        if field not in entry:
            if field in required:
                problems.append(f"{where}: \"{field}\" is missing")
        elif _fault(entry[field], kind):
            problems.append(f"{where}: \"{field}\" must be {_fault(entry[field], kind)}")
    for field in entry:
        if field not in required and field not in optional and not field.startswith("_"):
            problems.append(f"{where}: unknown field \"{field}\"")
    return len(problems) == count


def _check_inside(where, points, half, problems):
    for point in points:
        if max(abs(point[0]), abs(point[1])) > half:
            problems.append(f"{where}: ({point[0]:g}, {point[1]:g}) is outside the world, "
                            f"which ends {half:g} m from its middle")


def check(layout):
    """What is wrong with a parsed layout that can be told without building
    the map; an empty list when nothing is."""
    problems = []
    if not isinstance(layout, dict):
        return ["it must be a JSON object"]
    if not _check_fields(layout, "world", WORLD_FIELDS, WORLD_OPTIONAL, problems):
        return problems
    if layout["rock_above"] >= layout["snow_above"]:
        problems.append("world: \"rock_above\" must be below \"snow_above\"")
    half = layout["size"] / 2
    seen = set()
    for entry in layout["fixed_points"] + layout["features"]:
        if not isinstance(entry, dict):
            problems.append(f"world: {entry!r} must be an object")
            continue
        where = label(entry)
        entry_id = entry.get("id")
        if not isinstance(entry_id, str) or not ID.fullmatch(entry_id):
            problems.append(f"{where}: \"id\" must be lowercase letters, digits and _")
        elif entry_id in seen:
            problems.append(f"{where}: the id is used twice")
        else:
            seen.add(entry_id)
    if problems:
        return problems
    for point in layout["fixed_points"]:
        if _check_fields(point, label(point), {"id": "text", "name": "text", "at": "point"}, {"about": "text"}, problems):
            _check_inside(label(point), [point["at"]], half, problems)
    for feature in layout["features"]:
        _check_feature(feature, half, problems)
    if not problems:
        _check_arms(of_type(layout, "river"), problems)
        _check_joins(of_type(layout, "river"), problems)
    if not any(feature.get("type") == "coast" for feature in layout["features"]):
        problems.append("world: it needs a feature of type \"coast\"")
    if not problems:
        import settlements  # here, because it uses the checks of this module
        settlements.check(layout, problems)
    if not problems:
        import road_plan
        road_plan.check(layout, problems)
    return problems


def _check_feature(feature, half, problems):
    where = label(feature)
    kind = feature.get("type")
    if not isinstance(kind, str) or kind not in TYPES:
        problems.append(f"feature \"{feature['id']}\": unknown type {json.dumps(kind)} (one of {', '.join(TYPES)})")
        return
    required = {"id": "text", "type": "text", "name": "text", **TYPES[kind]}
    if kind in AREAS:
        if ("outline" in feature) == ("center" in feature):
            problems.append(f"{where}: it needs either an \"outline\", or a \"center\" and a \"radius\"")
            return
        required.update({"outline": "outline"} if "outline" in feature else {"center": "point", "radius": "positive"})
    if not _check_fields(feature, where, required, {"about": "text", **OPTIONAL.get(kind, {})}, problems):
        return
    points = [feature[field] for field in ("source", "ships_from") if field in feature]
    box = bounds(feature)
    if box:
        points += [box[:2], box[2:]] if "center" in feature else \
            feature.get("outline") or feature.get("line") or feature["course"]
    _check_inside(where, points, half, problems)
    if kind == "river":
        if ("course" in feature) != ("valley" in feature):
            problems.append(f"{where}: a \"course\" and a \"valley\" (its width) go together")
        if ("ships_from" in feature) != ("ship_width" in feature):
            problems.append(f"{where}: \"ships_from\" and \"ship_width\" go together")
        if "ships_from" in feature and "course" not in feature:
            problems.append(f"{where}: a river for ships needs a \"course\"")
        if ("arm_of" in feature) != ("share" in feature):
            problems.append(f"{where}: \"arm_of\" and \"share\" go together")
        if "ships_from" in feature and "joins" in feature:
            problems.append(f"{where}: ships cannot get to the sea on a river that joins another")
        if "arm_of" in feature and "joins" in feature:
            problems.append(f"{where}: an arm joins no river")
        if "arm_of" in feature and "course" not in feature:
            problems.append(f"{where}: an arm needs a \"course\"")
        if "arm_of" in feature and "ships_from" in feature:
            problems.append(f"{where}: an arm has no \"ships_from\"; ships take the river that it leaves")
        course = feature.get("course", [])
        for before, after in zip(course, course[1:]):
            if after[2] > before[2]:
                problems.append(f"{where}: its course rises from {before[2]:g} m to {after[2]:g} m "
                                f"at ({after[0]:g}, {after[1]:g})")


def _check_arms(rivers, problems):
    """Whether every arm leaves a river that can have arms, and leaves it some water."""
    shares = {river["id"]: 0.0 for river in rivers if "course" in river and "arm_of" not in river and "joins" not in river}
    for arm in rivers:
        if "arm_of" not in arm:
            continue
        if arm["arm_of"] not in shares:
            problems.append(f"{label(arm)}: \"arm_of\" must be a river with a \"course\" that is no arm itself "
                            f"and joins no other, and \"{arm['arm_of']}\" is not")
        else:
            shares[arm["arm_of"]] += arm["share"]
    problems += [f"river \"{river}\": its arms take all its water, {share:g} of it" for river, share in shares.items() if share >= 1]


def _check_joins(rivers, problems):
    """Whether what a river should join is a river, which does not in the end join that one."""
    joins = {river["id"]: river.get("joins") for river in rivers}
    for river in rivers:
        after, steps = river.get("joins"), 0
        if after and after not in joins:
            problems.append(f"{label(river)}: \"joins\" must be a river, and \"{after}\" is not")
        while joins.get(after) and steps < len(joins):
            after, steps = joins[after], steps + 1
        if after == river["id"] or steps == len(joins):
            problems.append(f"{label(river)}: the river that it joins comes back to it")

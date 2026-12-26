"""Traces the rivers of the world map (build_world.py): downhill from each
source until a lake or the sea.

- A river takes the steepest way down. In a hollow, where every way leads up,
  it does what water does: it rises until it finds the lowest way out, and
  from then on it has cut a bed through that rim. So its **level**, the
  height of its water, never rises, and is never above the ground; where it
  is below, the river lies in a cut that deep. The height layer does not have
  these cuts, because a river may change its whole course when something
  upstream moves, and the ground must not.
- A river with a course in the layout never leaves the valley of that course.
- A lake ends a river. A river whose source is in a lake is that lake's
  outflow, and starts where the lake spills over. A lake that lies higher
  than the river is in its way, and it goes round.
- Where two rivers meet, the shorter one joins the longer one. When the layout says which
  one it "joins", it goes no farther than that one. Each is traced on its own first, so
  the order in the layout makes no difference.
- An arm leaves a river, and does not look for its way: the land of a delta is too flat
  for that. It goes along its course in the layout, until that comes to water. So does a
  river from the place where ships can sail it, or where its first arm leaves it.

This gives the cells that a river goes through. Where it winds between them, and how
wide and deep it is, comes from courses.py.
"""

import heapq

from layout import LayoutError, label

SEA = -1
# How much one metre of cut counts against length, when a river picks its way
# out of a hollow: at 5 m of cut, a metre counts as two.
CUT_COST = 0.2


class River:
    def __init__(self, feature, cells, levels, end):
        self.feature, self.cells, self.levels = feature, cells, levels
        self.end = end  # SEA or the number of a lake
        self.leaves = 0  # the number of the lake it flows out of
        self.joins, self.join_at = None, 0  # another River, and where in its cells
        self.arm_of, self.leaves_at = None, 0  # the River that it is an arm of, and where in its cells

    def lower(self, start, level):
        """Brings the river down to at most [level] from its cell [start] on,
        and every river it flows into."""
        for i in range(start, len(self.levels)):
            self.levels[i] = min(self.levels[i], level)
        if self.joins:
            self.joins.lower(self.join_at, self.levels[-1])


class Tracer:
    def __init__(self, height, water, lake_levels, sea_level, valleys):
        """[height] and [water] are square layers; [water] is SEA, 0 for land
        or the number of a lake, whose level is lake_levels[number].
        [valleys] has a mask for the id of each river that has a course."""
        self.size = height.shape[0]
        self.ground = height.ravel().tolist()
        self.water = water.ravel().tolist()
        self.lake_levels, self.sea_level = lake_levels, sea_level
        self.valleys = {river: mask.ravel().tolist() for river, mask in valleys.items()}

    def surface(self, cell):
        water = self.water[cell]
        if water == 0:
            return self.ground[cell]
        return self.sea_level if water == SEA else self.lake_levels[water]

    def neighbours(self, cell):
        """(neighbour, distance in pixels) for the up to eight there are."""
        row, column = divmod(cell, self.size)
        for r in range(max(row - 1, 0), min(row + 2, self.size)):
            for c in range(max(column - 1, 0), min(column + 2, self.size)):
                if r != row or c != column:
                    yield r * self.size + c, 1.0 if r == row or c == column else 1.4142135623730951

    def trace(self, feature, start, goal=None):
        """The river [feature] from the cell [start] to a lake or the sea, or to the River [goal]."""
        goals = set(goal.cells) if goal else ()
        own_lake = max(self.water[start], 0)
        if self.water[start] == SEA:
            raise LayoutError([f"{label(feature)}: its source is in the sea"])

        valley = self.valleys.get(feature["id"])

        def ends(cell):
            return self.water[cell] not in (0, own_lake) or cell in goals

        def closed(cell, level):
            """A lake that lies higher, or the ground outside its valley."""
            if cell in goals:
                return False
            return (ends(cell) and self.surface(cell) > level) or (valley is not None and not valley[cell])

        path, level = [start], self.surface(start)
        while not ends(path[-1]):
            best, steepest = None, 0.0
            for cell, distance in self.neighbours(path[-1]):
                slope = (self.surface(cell) - level) / distance
                if slope < steepest and not closed(cell, level):
                    best, steepest = cell, slope
            path += [best] if best is not None else self._way_out(feature, path[-1], level, ends, closed)
            level = min(level, self.surface(path[-1]))
        path = _without_loops(path)
        if own_lake:
            last = max(i for i, cell in enumerate(path) if self.water[cell] == own_lake)
            path = path[last + 1:]
            level = self.lake_levels[own_lake]
        else:
            level = self.surface(path[0])
        levels = []
        for cell in path:
            level = min(level, self.surface(cell))
            levels.append(level)
        river = River(feature, path, levels, self.water[path[-1]])
        river.leaves = own_lake
        return river

    def _way_out(self, feature, start, level, ends, closed):
        """The cells from a hollow (without [start]) to the first one that
        lies lower or ends the river, over the lowest rim."""
        flooded, seen, heap, out = set(), {start}, [(level, start)], None
        while heap:
            height, cell = heapq.heappop(heap)
            flooded.add(cell)
            if cell != start and (height < level or ends(cell)):
                out = cell
                break
            for other, _ in self.neighbours(cell):
                if other not in seen and not closed(other, level):
                    seen.add(other)
                    heapq.heappush(heap, (self.surface(other), other))
        if out is None:
            along = " along its course" if "course" in feature else ""
            raise LayoutError([f"{label(feature)}: it finds no way{along} to a lake or the sea" + (
                f", or to \"{feature['joins']}\"" if "joins" in feature else "")])
        # The best way through what was flooded: short, and with little to cut.
        costs, before, heap = {start: 0.0}, {}, [(0.0, start)]
        while heap:
            cost, cell = heapq.heappop(heap)
            if cell == out:
                break
            if cost > costs[cell]:
                continue
            for other, distance in self.neighbours(cell):
                if other in flooded:
                    new = cost + distance * (1.0 + CUT_COST * max(self.surface(other) - level, 0.0))
                    if new < costs.get(other, float("inf")):
                        costs[other], before[other] = new, cell
                        heapq.heappush(heap, (new, other))
        way = [out]
        while before[way[-1]] != start:
            way.append(before[way[-1]])
        return way[::-1]


def _without_loops(path):
    """The path with every detour that comes back to one of its cells cut out."""
    kept, position = [], {}
    for cell in path:
        if cell in position:
            for dropped in kept[position[cell] + 1:]:
                del position[dropped]
            del kept[position[cell] + 1:]
        else:
            position[cell] = len(kept)
            kept.append(cell)
    return kept


def _on(river, way, tracer):
    """(Which of the cells of [river] is nearest to the start of [way], cells side by side; the
    cells from there along it to the first water; and the levels there)."""
    row, column = divmod(way[0], tracer.size)

    def away(i):
        r, c = divmod(river.cells[i], tracer.size)
        return (r - row) ** 2 + (c - column) ** 2, i

    at = min(range(len(river.cells)), key=away)
    cells = between(river.cells[at], way[0], tracer.size) + way[1:]
    ends = next((i for i, cell in enumerate(cells) if i > 0 and tracer.water[cell] != 0), None)
    if ends is None:
        return at, None, None
    cells = _without_loops(cells[:ends + 1])
    levels, level = [], river.levels[at]
    for cell in cells:
        level = min(level, max(tracer.surface(cell), tracer.surface(cells[-1])))
        levels.append(level)
    return at, cells, levels


def _laid(feature, traced, way, tracer):
    """The river [feature] that goes along [way] from the cell of [traced] nearest to its
    start on: that river itself as it goes on, or an arm of it."""
    at, cells, levels = _on(traced, way, tracer)
    if cells is None:
        raise LayoutError([f"{label(feature)}: its course does not come to a lake or the sea"])
    own = feature["id"] == traced.feature["id"]
    if own:
        cells, levels = traced.cells[:at] + cells, traced.levels[:at] + levels
    river = River(feature, cells, levels, tracer.water[cells[-1]])
    if own:
        river.leaves = traced.leaves
    else:
        river.arm_of, river.leaves_at = traced, at
    return river


def between(start, end, size):
    """The cells from one to another, both included, side by side."""
    (row, column), (down, right) = divmod(start, size), divmod(end, size)
    steps = max(abs(down - row), abs(right - column))
    return [round(row + (down - row) * i / steps) * size + round(column + (right - column) * i / steps)
            for i in range(steps + 1)] if steps else [start]


def _in_order(rivers):
    """The longer before the shorter, but none before the one that it joins by the layout."""
    left, order = sorted(rivers, key=lambda r: (-len(r.cells), r.feature["id"])), []
    while left:
        waiting = {river.feature["id"] for river in left}
        order.append(next(river for river in left if river.feature.get("joins") not in waiting))
        left.remove(order[-1])
    return order


def trace_all(features, starts, tracer, ways):
    """Every river, traced from its start cell and joined where they meet, by
    the features' order. [ways] has the cells along the course of each arm, and of each
    river that keeps to its course from some place on, by their ids."""
    by_id = {}
    for feature, start in zip(features, starts):
        if "arm_of" not in feature and "joins" not in feature:
            river = tracer.trace(feature, start)
            by_id[feature["id"]] = _laid(feature, river, ways[feature["id"]], tracer) if feature["id"] in ways else river
    for feature in features:
        if "arm_of" in feature:
            by_id[feature["id"]] = _laid(feature, by_id[feature["arm_of"]], ways[feature["id"]], tracer)
    left = [(feature, start) for feature, start in zip(features, starts) if "joins" in feature]
    while left:
        feature, start = next(entry for entry in left if entry[0]["joins"] in by_id)
        river = tracer.trace(feature, start, by_id[feature["joins"]])
        by_id[feature["id"]] = _laid(feature, river, ways[feature["id"]], tracer) if feature["id"] in ways else river
        left.remove((feature, start))
    rivers = [by_id[feature["id"]] for feature in features]
    # Cell: (River, its place in the river's cells). An arm's first cell is of the river it leaves.
    taken = {cell: (arm, place) for arm in reversed(rivers) if arm.arm_of
             for place, cell in enumerate(arm.cells) if place and tracer.water[cell] == 0}
    for river in _in_order([river for river in rivers if not river.arm_of]):
        for i, cell in enumerate(river.cells):
            if tracer.water[cell] != 0:
                break  # Two rivers may end in the same cell of a lake.
            # It joins a river it reaches, or one right beside it and no higher.
            # Its own arms leave it.
            beside = [taken[cell]] if cell in taken else [
                taken[other] for other, _ in tracer.neighbours(cell)
                if other in taken and taken[other][0].levels[taken[other][1]] <= river.levels[i]]
            beside = [at for at in beside if at[0].arm_of is not river]
            if not beside:
                continue
            other, at = min(beside, key=lambda t: (t[0].levels[t[1]], t[0].feature["id"], t[1]))
            step = [] if cell in taken else [other.cells[at]]
            river.cells = river.cells[:i + 1] + step
            river.levels = river.levels[:i + 1] + [other.levels[at]] * len(step)
            river.joins, river.join_at, river.end = other, at, other.end
            river.lower(len(river.levels) - 1, river.levels[-1])
            break
        for place, cell in enumerate(river.cells):
            if tracer.water[cell] == 0:
                taken.setdefault(cell, (river, place))
    for river in rivers:
        end = tracer.surface(river.cells[-1])
        if not river.joins and river.levels[-1] < end:
            raise LayoutError([f"{label(river.feature)}: a river that joins it lies lower than the lake it ends in; "
                               "give that one a course of its own"])
        wanted = river.feature.get("joins")
        if wanted and (river.joins is None or river.joins.feature["id"] != wanted):
            raise LayoutError([f"{label(river.feature)}: it should join \"{wanted}\", but it " + (
                f"joins \"{river.joins.feature['id']}\"" if river.joins else "comes to a lake or the sea first")])
        if river.joins and "ships_from" in river.feature:
            raise LayoutError([f"{label(river.feature)}: ships cannot get to the sea on it, for it joins {label(river.joins.feature)}"])
        if river.arm_of and river.arm_of.joins:
            raise LayoutError([f"{label(river.feature)}: the river it leaves joins {label(river.arm_of.joins.feature)}, "
                               "and so has no arms"])
        if "ships_from" in river.feature and river.end != SEA:
            raise LayoutError([f"{label(river.feature)}: ships cannot get to the sea on it, for it ends in a lake"])
    return rivers

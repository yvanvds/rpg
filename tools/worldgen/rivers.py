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
- Where two rivers meet, the shorter one joins the longer one. Each is traced
  on its own first, so the order in the layout makes no difference.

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

    def trace(self, feature, start):
        own_lake = max(self.water[start], 0)
        if self.water[start] == SEA:
            raise LayoutError([f"{label(feature)}: its source is in the sea"])

        valley = self.valleys.get(feature["id"])

        def ends(cell):
            return self.water[cell] not in (0, own_lake)

        def closed(cell, level):
            """A lake that lies higher, or the ground outside its valley."""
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
            raise LayoutError([f"{label(feature)}: it finds no way{along} to a lake or the sea"])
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


def trace_all(features, starts, tracer):
    """Every river, traced from its start cell and joined where they meet, by
    the features' order."""
    rivers = [tracer.trace(feature, start) for feature, start in zip(features, starts)]
    taken = {}  # cell: (River, its place in the river's cells)
    for river in sorted(rivers, key=lambda r: (-len(r.cells), r.feature["id"])):
        for i, cell in enumerate(river.cells):
            if tracer.water[cell] != 0:
                break  # Two rivers may end in the same cell of a lake.
            # It joins a river it reaches, or one right beside it and no higher.
            beside = [taken[cell]] if cell in taken else [
                taken[other] for other, _ in tracer.neighbours(cell)
                if other in taken and taken[other][0].levels[taken[other][1]] <= river.levels[i]]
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
    return rivers

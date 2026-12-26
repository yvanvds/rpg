"""Turns a layout (layout.py) into the coarse layers of the world map: the
ground's height, land and sea, biomes, water, and which feature is where.

**Local**: a feature changes the map only within its own shape and a fixed
reach round it, because every shape fades out to exactly nothing and the noise
depends only on the position (noise.py). The reach is BEND_REACH, plus
LAKE_MARGIN for a lake and COAST_RISE for a coast. What rivers do is the one
exception, so it is never in the height layer: see rivers.py and courses.py.

The steps, each in an order that does not depend on the layout's: the coast
gives the base height; hills and mountains stand on it; passes and river
valleys are cut into that; then the lakes are laid in it.
"""

import zlib

import numpy as np

import courses
import rivers
import settlements
from layout import LayoutError, bounds, label, of_type
from noise import fractal, ridged, smoothstep

# Shapes are bent by noise so that they don't look drawn with a ruler: at most
# BEND metres along each axis, so BEND_REACH in all, and about 250 m on average.
BEND = 450.0
BEND_REACH = 640.0
# Round a fixed point the bending fades out, so that what lies
# beside it in the layout lies beside it on the map.
PIN = 1500.0
# Metres inland over which the ground rises to the coast's "height", and out
# to sea over which it falls to SEA_DEPTH.
COAST_RISE = 4000.0
SEA_FALL = 2500.0
SEA_DEPTH = 120.0
# Metres from the shore over which the relief fades in: that of the open land
# more slowly, because the ground there is still low.
SHORE = 500.0
LOW_SHORE = 2200.0
# Metres inside the edge of an area over which it takes full effect.
AREA_FADE = 600.0
# Metres round a lake over which the ground comes down to its shore.
LAKE_MARGIN = 300.0
ROLLING = 75.0  # metres: the relief of open land
DUNES = 16.0  # metres: the relief of a desert
# Metres inside the edge of a marsh over which the ground comes down to it, and its own relief.
MARSH_FADE, MARSH_ROLL = 350.0, 1.2
# The sea off a marsh is shallow, for the mud that its river brings: so deep at its shore, and so much
# deeper a metre out; its shoals and hollows are so high, in metres; and it ends this far from the marsh.
FLATS, FLATS_END = (0.3, 0.0045, 0.8), 380.0

NO_WATER, SEA, LAKE, RIVER = 0, 1, 2, 3
WATER = ["none", "sea", "lake", "river"]
BIOMES = ["sea", "lake", "grassland", "plains", "heath", "forest", "desert", "rock", "snow", "marsh"]
BIOME = {name: i for i, name in enumerate(BIOMES)}


def feature_number(feature):
    """What stands for the feature in the feature layer: from its id alone, so
    that adding one never renumbers the others. 0 is no feature."""
    return zlib.crc32(feature["id"].encode())


class World:
    """The layers of [layout] at [pixel] metres a pixel, as square arrays:
    row 0 is the north edge (the least z), column 0 the west edge."""

    def __init__(self, layout, pixel):
        self.layout, self.pixel = layout, pixel
        self.size = round(layout["size"] / pixel)
        if self.size < 8 or self.size * pixel != layout["size"]:
            raise LayoutError([f"world: {pixel:g} m a pixel does not divide its size of {layout['size']:g} m"])
        self.seed = layout["seed"]
        self.sea_level = float(layout["sea_level"])
        middle = (np.arange(self.size) + 0.5) * pixel - layout["size"] / 2
        self.x, self.z = np.meshgrid(middle, middle)
        self._bend()
        self.covers = {}  # feature id: where it is, as a mask
        self.valleys = {}  # river id: its valley, as a mask
        self._shape_ground()
        self._lay_lakes()
        self._check_places()
        self._trace_rivers()
        settlements.check_places(self)
        self._name_features()
        self._choose_biomes()

    # -- Places ------------------------------------------------------------

    def cell_of(self, point):
        """(row, column) of the pixel that holds [x, z]."""
        column, row = (int(min(max((v + self.layout["size"] / 2) // self.pixel, 0), self.size - 1)) for v in point[:2])
        return row, column

    def place_of(self, cell):
        """(x, z) of the middle of a pixel, given as row * size + column."""
        row, column = divmod(int(cell), self.size)
        return float(self.x[row, column]), float(self.z[row, column])

    def bent_cell(self, point):
        """The pixel, as row * size + column, where the bending puts [x, z]: it
        is moved as the shapes round it are."""
        return int(np.argmin((self.bent_x - point[0]) ** 2 + (self.bent_z - point[1]) ** 2))

    # -- Shapes ------------------------------------------------------------

    def _bend(self):
        pinned = np.ones_like(self.x)
        for point in self.layout["fixed_points"]:
            dx, dz = self.x - point["at"][0], self.z - point["at"][1]
            pinned = np.minimum(pinned, smoothstep(np.sqrt(dx * dx + dz * dz) / PIN))
        def bend(channel):
            noise = 2.8 * fractal(self.x, self.z, self.seed, channel, 2600.0, 7)
            return BEND * pinned * noise / np.sqrt(1.0 + noise * noise)

        self.bent_x, self.bent_z = self.x + bend("bend_x"), self.z + bend("bend_z")

    def _window(self, feature, reach):
        """The part of the map within [reach] of a feature, as slices."""
        x0, z0, x1, z1 = bounds(feature)
        half, reach = self.layout["size"] / 2, reach + BEND_REACH + self.pixel
        return tuple(slice(max(int((low - reach + half) // self.pixel), 0), max(int((high + reach + half) // self.pixel) + 1, 0))
                     for low, high in ((z0, z1), (x0, x1)))

    def _inside(self, feature, reach=0.0):
        """Metres from the edge of an area: above 0 inside it, below outside,
        and minus infinity farther than [reach] away from it."""
        distance = np.full_like(self.x, -np.inf)
        window = self._window(feature, reach)
        x, z = self.bent_x[window], self.bent_z[window]
        if "center" in feature:
            dx, dz = x - feature["center"][0], z - feature["center"][1]
            found = feature["radius"] - np.sqrt(dx * dx + dz * dz)
        else:
            outline = feature["outline"]
            inside = np.zeros(x.shape, bool)
            for (ax, az), (bx, bz) in zip(outline, outline[1:] + outline[:1]):
                if az != bz:
                    inside ^= ((az > z) != (bz > z)) & (x < (bx - ax) * (z - az) / (bz - az) + ax)
            found, _ = _to_line(x, z, outline + outline[:1])
            found = np.where(inside, found, -found)
        distance[window] = np.where(found >= -reach, found, -np.inf)
        return distance

    def _along(self, feature, line, reach):
        """(distance to a line, the line's third value at its nearest point);
        infinity farther than [reach] away from it."""
        distance, value = np.full_like(self.x, np.inf), np.zeros_like(self.x)
        window = self._window(feature, reach)
        distance[window], value[window] = _to_line(self.bent_x[window], self.bent_z[window], line)
        return distance, value

    def _weight(self, *types):
        """How much each pixel is in an area of one of [types], 0 to 1."""
        weight = np.zeros_like(self.x)
        for feature in of_type(self.layout, *types):
            inside = self._inside(feature)
            self.covers[feature["id"]] = inside > 0
            weight = np.maximum(weight, smoothstep(inside / AREA_FADE))
        return weight

    # -- Height ------------------------------------------------------------

    def _shape_ground(self):
        x, z, seed = self.x, self.z, self.seed
        shore = np.full_like(x, -np.inf)  # metres inland, below 0 at sea
        base = np.zeros_like(x)
        for coast in of_type(self.layout, "coast"):
            inside = self._inside(coast, SEA_FALL)
            self.covers[coast["id"]] = inside > 0
            shore = np.maximum(shore, inside)
            base = np.maximum(base, coast["height"] * _rise(inside / COAST_RISE))
        self.land = ~_reached_from_edge(shore <= 0)
        self.shore = shore
        edge = np.concatenate([self.land[0], self.land[-1], self.land[:, 0], self.land[:, -1]])
        if edge.any():
            coasts = ", ".join(label(c) for c in of_type(self.layout, "coast") if (
                self.covers[c["id"]][[0, -1]].any() or self.covers[c["id"]][:, [0, -1]].any()))
            raise LayoutError([f"{coasts}: it reaches the edge of the world, which must be sea all round"])

        flat = self._weight("flatland")
        desert = self._weight("desert")
        self._weight("forest")
        rolling = ROLLING * fractal(x, z, seed, "rolling", 2000.0, 7) * (1.0 - 0.8 * np.maximum(flat, desert)) \
            * smoothstep(shore / LOW_SHORE)
        dunes = DUNES * desert * ridged(x, z, seed, "dunes", 520.0, 3)
        hills, peaks = np.zeros_like(x), np.zeros_like(x)
        for feature in of_type(self.layout, "hills"):
            inside = self._inside(feature)
            self.covers[feature["id"]] = inside > 0
            hills = np.maximum(hills, feature["height"] * smoothstep(inside / AREA_FADE))
        # A range is narrower and lower in some places than in others.
        pinch = 1.0 + np.clip(0.35 + 1.2 * fractal(x, z, seed, "range_width", 1900.0, 3), 0.0, 1.0)
        swell = np.clip(0.8 + 0.8 * fractal(x, z, seed, "range_height", 2300.0, 2), 0.45, 1.0)
        for feature in of_type(self.layout, "mountains"):
            half = feature["width"] / 2
            distance, _ = self._along(feature, [[*p, 0.0] for p in feature["line"]], half)
            slope = np.clip(1.0 - pinch * distance / half, 0.0, 1.0)
            self.covers[feature["id"]] = slope > 0
            peaks = np.maximum(peaks, feature["height"] * (0.45 * slope * slope + 0.55 * smoothstep(slope)))
        hills *= 0.3 + 0.7 * np.clip(0.5 + 0.9 * fractal(x, z, seed, "hills", 1100.0, 6), 0.0, 1.0)
        peaks *= swell * (0.3 + 0.7 * ridged(x, z, seed, "mountains", 1500.0, 7))
        fade = smoothstep(shore / SHORE)
        marshes = self._marshes()
        self.marsh = np.max([np.zeros_like(x), *(share for share, _ in marshes)], axis=0)  # how much each pixel is in one
        height = self._cut(base + (rolling + dunes + hills + peaks) * fade + self.sea_level, marshes)
        # Metres that the ranges add, after the cuts: the erosion lifts them (erode.py).
        self.ranges = np.where(self.land, height - self._cut(base + (rolling + dunes + hills) * fade + self.sea_level, marshes), 0.0)
        lowest_land = self.sea_level + 0.5
        depth = np.maximum(SEA_DEPTH * _rise(-shore / SEA_FALL), 0.5)
        self.height = np.where(self.land, np.maximum(height, lowest_land), self.sea_level - self._flats(depth))

    def _flats(self, depth):
        """The [depth] of the sea, less of it off a marsh: mud flats and shoals."""
        for feature in of_type(self.layout, "marsh"):
            share = smoothstep(1.0 + self._inside(feature, FLATS_END) / FLATS_END)
            shoals = 0.5 + 0.9 * fractal(self.x, self.z, self.seed, "shoals", 210.0, 3)
            flat = FLATS[0] + FLATS[1] * np.maximum(-self.shore, 0.0) + FLATS[2] * np.clip(shoals, 0.0, 1.0)
            depth = depth + (np.minimum(flat, depth) - depth) * share
        return depth

    def _marshes(self):
        """Of each marsh: (how much each pixel is in it, 0 to 1; how high the ground is there)."""
        found = []
        for feature in of_type(self.layout, "marsh"):
            inside = self._inside(feature)
            self.covers[feature["id"]] = inside > 0
            roll = MARSH_ROLL * fractal(self.x, self.z, self.seed, "marsh", 260.0, 4)
            found.append((smoothstep(inside / MARSH_FADE), feature["height"] + roll))
        return found

    def _cut(self, height, marshes):
        """[height] with the passes and the river valleys cut into it, and lowered to the [marshes]."""
        depth = np.zeros_like(height)
        for share, floor in marshes:
            depth = np.maximum(depth, np.maximum(height - floor, 0.0) * share)
        for feature in of_type(self.layout, "pass", "river"):
            if feature["type"] == "pass":
                width, line = feature["width"], [[*p, feature["height"]] for p in feature["line"]]
            elif "course" in feature:
                width, line = feature["valley"], feature["course"]
            else:
                continue
            # Level over a quarter of the width, then up to the sides.
            distance, floor = self._along(feature, line, width / 2)
            across = distance / (width / 2)
            (self.covers if feature["type"] == "pass" else self.valleys)[feature["id"]] = across < 1.0
            floor = floor + np.where(across < 1.0, 4.0 * across, 0.0)
            depth = np.maximum(depth, np.maximum(height - floor, 0.0) * (1.0 - smoothstep((across - 0.25) / 0.75)))
        return height - depth

    def _lay_lakes(self):
        self.lakes = of_type(self.layout, "lake")
        self.lake_levels = {}
        self.lake_insides = {}  # by a lake's number: metres inside its shore
        self.water = np.where(self.land, 0, rivers.SEA)
        ground, claimed = self.height.copy(), {}
        for number, lake in enumerate(self.lakes, 1):
            inside = self._inside(lake, LAKE_MARGIN)
            mask, near = inside > 0, inside > -np.inf
            self.covers[lake["id"]], self.lake_insides[number] = mask, inside
            if not mask.any():
                raise LayoutError([f"{label(lake)}: it is smaller than a pixel of the map"])
            for other, theirs in claimed.items():
                if (theirs & near).any():
                    raise LayoutError([f"{label(lake)}: it is less than {2 * LAKE_MARGIN:g} m from lake \"{other}\""])
            claimed[lake["id"]] = near
            shore = near & ~mask & (inside > -2.5 * self.pixel)
            level = float(ground[shore].min()) if shore.any() else self.sea_level
            if level <= self.sea_level + 1.0 or not self.land[mask].all():
                raise LayoutError([f"{label(lake)}: it runs into the sea"])
            self.lake_levels[number] = level
            bed = level - 0.5 - lake["depth"] * smoothstep(inside / AREA_FADE * 2.0)
            low = level + 0.3
            beside = low + (ground - low) * smoothstep(-inside / LAKE_MARGIN)
            self.height = np.where(mask, bed, np.where(near, beside, self.height))
            self.ranges = np.where(near, self.ranges * smoothstep(-inside / LAKE_MARGIN), self.ranges)
            self.water = np.where(mask, number, self.water)

    # -- Checks and water --------------------------------------------------

    def _check_places(self):
        problems = []
        for point in self.layout["fixed_points"]:
            water = self.water[self.cell_of(point["at"])]
            if water:
                where = "the sea" if water == rivers.SEA else label(self.lakes[water - 1])
                problems.append(f"{label(point)}: ({point['at'][0]:g}, {point['at'][1]:g}) is under water, in {where}")
        if problems:
            raise LayoutError(problems)

    def _trace_rivers(self):
        features = of_type(self.layout, "river")
        # So a source stays in its lake or its valley.
        starts = [self.bent_cell(feature["source"]) for feature in features]
        ways = {feature["id"]: self._cells_along(feature["course"]) for feature in features if "arm_of" in feature}
        for feature in features:
            places = [feature[key] for key in ("ships_from",) if key in feature]
            places += [arm["source"] for arm in features if arm.get("arm_of") == feature["id"]]
            if places:
                # From the first of them on it keeps to its course too.
                way = self._cells_along(feature["course"])
                line = np.array([self.place_of(cell) for cell in way])
                first = min(int(np.argmin(np.hypot(*(line - self.place_of(self.bent_cell(place))).T))) for place in places)
                ways[feature["id"]] = way[first:]
        self.rivers = rivers.trace_all(features, starts, rivers.Tracer(
            self.height, self.water, self.lake_levels, self.sea_level, self.valleys), ways)
        courses.lay_all(self, self.rivers)
        self.water_kind = np.where(self.water == rivers.SEA, SEA, np.where(self.water > 0, LAKE, NO_WATER))
        self.water_level = np.where(self.water == rivers.SEA, self.sea_level, np.nan)
        for number, level in self.lake_levels.items():
            self.water_level[self.water == number] = level
        for river in self.rivers:
            mask = np.zeros(self.height.shape, bool)
            for point in river.line:
                for at in self._cells_within(point, point[courses.WIDTH] / 2):
                    if self.water[at] == 0:
                        mask[at] = True
                        self.water_kind[at] = RIVER
                        self.water_level[at] = np.fmin(self.water_level[at], point[courses.LEVEL])
            self.covers[river.feature["id"]] = mask

    def _cells_along(self, line):
        """The pixels along a line of the layout, side by side, where the bending puts it."""
        places = [(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for a, b in zip(line, line[1:]) for t in np.arange(0.0, 1.0, 0.125)]
        found = []
        for cell in (self.bent_cell(place) for place in [*places, line[-1]]):
            found += rivers.between(found[-1], cell, self.size)[1:] if found else [cell]
        return found

    def _cells_within(self, point, reach):
        """(row, column) of the pixel that holds [x, z], and of those whose middle is within [reach] metres."""
        row, column = self.cell_of(point)
        yield row, column
        more = int(reach / self.pixel + 0.5)
        for r in range(max(row - more, 0), min(row + more + 1, self.size)):
            for c in range(max(column - more, 0), min(column + more + 1, self.size)):
                if (r, c) != (row, column) and (self.x[r, c] - point[0]) ** 2 + (self.z[r, c] - point[1]) ** 2 <= reach * reach:
                    yield r, c

    # -- Names and biomes --------------------------------------------------

    def _name_features(self):
        """Where features lie over one another, water comes first, and then
        the smallest."""
        def order(feature):
            first = {"river": 0, "lake": 1}.get(feature["type"], 2)
            return first, int(self.covers[feature["id"]].sum()), feature["id"]

        self.features = np.zeros(self.height.shape, np.uint32)
        for feature in sorted(self.layout["features"], key=order, reverse=True):
            self.features[self.covers[feature["id"]]] = feature_number(feature)

    def _choose_biomes(self):
        biome = np.full(self.height.shape, BIOME["grassland"], np.uint8)
        # Each of these goes over the ones before it.
        for kind, name in (("flatland", "plains"), ("hills", "heath"), ("desert", "desert"), ("forest", "forest"), ("marsh", "marsh")):
            for feature in of_type(self.layout, kind):
                biome[self.covers[feature["id"]]] = BIOME[name]
        ragged = self.height + 60.0 * fractal(self.x, self.z, self.seed, "snow_line", 500.0, 4)
        biome[ragged > self.layout["rock_above"]] = BIOME["rock"]
        biome[ragged > self.layout["snow_above"]] = BIOME["snow"]
        biome[self.water > 0] = BIOME["lake"]
        biome[~self.land] = BIOME["sea"]
        self.biome = biome

    def layers(self):
        """{file name: array}, in the types they are written in."""
        return {
            "height": self.height.astype("<f4"),
            "land": self.land.astype("u1"),
            "biome": self.biome.astype("u1"),
            "water": self.water_kind.astype("u1"),
            "water_level": self.water_level.astype("<f4"),
            "feature": self.features.astype("<u4"),
        }


def _rise(t):
    """0 at 0 and 1 from 1 on, steepest at the start."""
    t = 1.0 - np.clip(t, 0.0, 1.0)
    return 1.0 - t * t


def _reached_from_edge(open_cells):
    """The part of a mask that hangs together with the edge of the map: a
    pond that the bent coast leaves inland is not the sea."""
    size = open_cells.shape[0]
    is_open = np.pad(open_cells, 1).ravel().tolist()
    wide = size + 2
    reached = bytearray(len(is_open))
    edge = range(1, size + 1)
    stack = [cell for i in edge for cell in (wide + i, size * wide + i, i * wide + 1, i * wide + size) if is_open[cell]]
    while stack:
        cell = stack.pop()
        if not reached[cell]:
            reached[cell] = 1
            stack += [other for other in (cell - 1, cell + 1, cell - wide, cell + wide) if is_open[other] and not reached[other]]
    return np.frombuffer(reached, np.uint8).reshape(wide, wide)[1:-1, 1:-1] > 0


def _to_line(x, z, line):
    """(distance to a line of points, their third value where it is nearest,
    or 0 when they have none)."""
    nearest, value = np.full_like(x, np.inf), np.zeros_like(x)
    for a, b in zip(line, line[1:]):
        dx, dz = b[0] - a[0], b[1] - a[1]
        length = dx * dx + dz * dz
        t = np.clip(((x - a[0]) * dx + (z - a[1]) * dz) / length, 0.0, 1.0) if length else np.zeros_like(x)
        ox, oz = x - (a[0] + t * dx), z - (a[1] + t * dz)
        distance = ox * ox + oz * oz
        closer = distance < nearest
        nearest = np.where(closer, distance, nearest)
        if len(a) > 2:
            value = np.where(closer, a[2] + t * (b[2] - a[2]), value)
    return np.sqrt(nearest), value

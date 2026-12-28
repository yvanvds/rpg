"""The pictures of the world map (build_world.py): shaded relief, biomes with a
legend, an overview of the settlements, and a map that names every feature."""

import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont

import courses
import terrain

FONT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "fonts", "EBGaramond-Variable.ttf")
# The pictures' width in pixels, whatever the layers' resolution.
WIDTH = 2048
DOCS_WIDTH = 1400

# Height above the sea in metres, and the colour of the ground there.
LAND_COLOURS = [(0, (126, 154, 98)), (60, (147, 170, 108)), (140, (186, 184, 126)), (260, (182, 157, 112)),
                (430, (150, 125, 100)), (620, (156, 148, 142)), (800, (240, 240, 240))]
SEA_COLOURS = [(-120, (38, 74, 104)), (-60, (58, 104, 134)), (0, (120, 168, 182))]
WATER_COLOUR = (52, 108, 150)
BROOK_COLOUR = (44, 92, 140)
# On the map of the world a brook shows from where it is so many metres wide: the smaller ones would only fill it.
BROOKS_FROM = 1.5
# Where ships can sail a river, and the dashes along its middle: so many metres, and as many between.
SHIPS_COLOUR, SHIPS_LINE, SHIPS_DASH = (24, 62, 116), (236, 226, 190), 110.0
BIOME_COLOURS = {
    "sea": (62, 106, 136), "lake": WATER_COLOUR, "grassland": (158, 184, 112), "plains": (214, 203, 128),
    "heath": (164, 146, 110), "forest": (62, 104, 66), "desert": (226, 180, 112), "rock": (134, 128, 124),
    "snow": (246, 246, 248), "marsh": (92, 140, 128),
}
INK, PAPER = (34, 28, 22), (250, 244, 228)
MARK = (176, 32, 28)
# How a settlement is marked: the colour of its mark and its name, and the mark's reach in pixels.
SETTLEMENT_LOOKS = {"city": (MARK, 13), "town": (INK, 8), "camp": ((150, 60, 4), 13), "camp, not in use": ((150, 60, 4), 11),
                    "dryad grove": ((14, 82, 40), 13), "fairy grove": ((124, 34, 122), 14)}
NAME_SIZES = {"city": 42, "town": 28, "camp": 25, "dryad grove": 25, "fairy grove": 25}
# A road on the overview, by its importance, or a way up into the mountains: its colour, how wide it is in pixels, and whether it is a row of dashes.
ROAD_LOOKS = {"main": ((122, 38, 22), 7, False), "lesser": ((122, 38, 22), 3, False), "track": ((122, 38, 22), 3, True), "path": ((14, 82, 40), 3, True),
              "climb": ((70, 34, 92), 3, True)}
ROAD_NAMES = {"main": "road between cities", "lesser": "road between towns", "track": "track to a camp", "path": "path to a grove", "climb": "mountain path"}
ROAD_DASH = 5  # points of the road in a dash, and as many between two
# The colour of a feature's name, by its type.
NAME_COLOURS = {"river": (16, 58, 104), "lake": (16, 58, 104), "coast": (12, 44, 72), "forest": (18, 60, 26),
                "mountains": (72, 36, 22), "pass": (120, 28, 24), "desert": (122, 66, 10)}


def _ramp(values, stops):
    at = [stop[0] for stop in stops]
    return np.stack([np.interp(values, at, [stop[1][c] for stop in stops]) for c in range(3)], axis=-1)


def _shade(world):
    """Light from the north-west: about 1 on level ground."""
    height = np.maximum(world.height, world.sea_level - 5.0)
    south, east = np.gradient(height * 1.6, world.pixel)
    light = (0.5 * east + 0.5 * south + 0.7071) / np.sqrt(east * east + south * south + 1.0)
    return np.clip(0.35 + 0.65 * light / 0.7071, 0.25, 1.35)[..., None]


def _image(colours):
    image = Image.fromarray(np.clip(colours, 0, 255).astype(np.uint8), "RGB")
    return image.resize((WIDTH, WIDTH), Image.LANCZOS if image.width > WIDTH else Image.BICUBIC)


class Canvas:
    def __init__(self, world, colours, brooks=(), ponds=()):
        self.world, self.image = world, _image(colours)
        self.draw = ImageDraw.Draw(self.image)
        self.scale = WIDTH / world.layout["size"]
        self.roads = ()  # Those of the overview.
        self._brooks(brooks)
        self._ponds(ponds)
        self._rivers()

    def at(self, x, z):
        half = self.world.layout["size"] / 2
        return (x + half) * self.scale, (z + half) * self.scale

    def _brooks(self, brooks):
        # Thinner than any river. Each gets wider on its way, so what shows is one piece.
        for line in brooks:
            shown = line[line[:, courses.WIDTH] >= BROOKS_FROM]
            if len(shown) > 1:
                self.draw.line([self.at(x, z) for x, z in shown[:, :2]], fill=BROOK_COLOUR, width=1)

    def _ponds(self, ponds):
        for places, pixel in ponds:
            for x, z in places:
                self.draw.rectangle([*self.at(x - pixel / 2, z - pixel / 2), *self.at(x + pixel / 2, z + pixel / 2)], fill=BROOK_COLOUR)

    def _rivers(self):
        # As wide as they are, and a pixel more on each side, or the small ones would not show.
        # They end where the sea begins.
        points = {river: [(*self.at(point[courses.X], point[courses.Z]), 1.0 + point[courses.WIDTH] * self.scale / 2)
                          for point in river.line if self.world.water[self.world.cell_of(point)] != terrain.rivers.SEA]
                  for river in self.world.rivers}
        for river in self.world.rivers:
            self._stroke(points[river], WATER_COLOUR)
        for river in self.world.rivers:
            if river.ships_from is not None:
                self._stroke(points[river][river.ships_from:], SHIPS_COLOUR)
        every = round(SHIPS_DASH / courses.STEP)
        for river in self.world.rivers:
            if river.ships_from is not None:
                ways = [(x, y) for x, y, _ in points[river][river.ships_from:]]
                for i in range(every // 2, len(ways) - every, 2 * every):
                    self.draw.line(ways[i:i + every], fill=SHIPS_LINE, width=2)

    def _stroke(self, points, colour):
        for (ax, ay, wide), (bx, by, _) in zip(points, points[1:]):
            self.draw.line([(ax, ay), (bx, by)], fill=colour, width=round(2 * wide))
            self.draw.ellipse([bx - wide, by - wide, bx + wide, by + wide], fill=colour)

    def text(self, xy, text, size, fill, anchor="mm"):
        self.draw.text(xy, text, font=_font(size), fill=fill, anchor=anchor, stroke_width=3 if size > 26 else 2, stroke_fill=PAPER)

    def point_mark(self, point, size=9):
        x, y = self.at(*point["at"])
        self.draw.ellipse([x - size, y - size, x + size, y + size], fill=MARK, outline=PAPER, width=3)

    def scale_bar(self):
        x, y = 60, WIDTH - 70
        length = 2000 * self.scale
        self.draw.rectangle([x - 16, y - 40, x + length + 60, y + 24], fill=PAPER, outline=INK)
        for i in range(2):
            self.draw.rectangle([x + i * length / 2, y, x + (i + 1) * length / 2, y + 10],
                                fill=INK if i == 0 else PAPER, outline=INK)
        for i in range(3):
            self.draw.text((x + i * length / 2, y - 6), f"{i} km" if i else "0", font=_font(24), fill=INK, anchor="mb")


    def ships_key(self):
        """What the colour of a ship river means, beside the scale bar."""
        if all(river.ships_from is None for river in self.world.rivers):
            return
        x, y = 60, WIDTH - 154
        self.draw.rectangle([x - 16, y - 34, x + 2000 * self.scale + 60, y + 18], fill=PAPER, outline=INK)
        self.draw.rectangle([x, y - 18, x + 70, y + 2], fill=SHIPS_COLOUR)
        self.draw.line([(x + 10, y - 8), (x + 60, y - 8)], fill=SHIPS_LINE, width=2)
        self.draw.text((x + 86, y - 8), "ships can sail here", font=_font(28), fill=INK, anchor="lm")


def _font(size):
    return ImageFont.truetype(FONT, size)


def _relief(world):
    height = world.height - world.sea_level
    colours = np.where(world.land[..., None], _ramp(height, LAND_COLOURS) * _shade(world), _ramp(height, SEA_COLOURS))
    colours[world.water > 0] = WATER_COLOUR
    return colours


def _biomes(world):
    palette = np.array([BIOME_COLOURS[name] for name in terrain.BIOMES], float)
    shade = 0.5 + 0.5 * _shade(world)
    return palette[world.biome] * np.where((world.biome == 0) | (world.water > 0), 1.0, shade[..., 0])[..., None]


def _legend(canvas):
    names = terrain.BIOMES
    share = [float((canvas.world.biome == i).sum()) / canvas.world.land.sum() for i in range(len(names))]
    left, top, line = 44, 44, 46
    canvas.draw.rectangle([left - 20, top - 20, left + 300, top + line * (len(names) + 1) - 6], fill=PAPER, outline=INK)
    for i, name in enumerate(names + ["river"]):
        y = top + i * line
        canvas.draw.rectangle([left, y, left + 40, y + 28], fill=BIOME_COLOURS.get(name, WATER_COLOUR), outline=INK)
        text = name if name in ("sea", "river") else f"{name}  {100 * share[i]:.1f}%"
        canvas.draw.text((left + 56, y + 14), text, font=_font(32), fill=INK, anchor="lm")


def _grid(canvas):
    half = int(canvas.world.layout["size"] // 2000)
    lines = Image.new("RGBA", canvas.image.size)
    draw = ImageDraw.Draw(lines)
    for km in range(-half, half + 1):
        strong = 130 if km == 0 else 60
        x, y = canvas.at(km * 1000, km * 1000)
        draw.line([(x, 0), (x, WIDTH)], fill=(*INK, strong), width=1)
        draw.line([(0, y), (WIDTH, y)], fill=(*INK, strong), width=1)
    canvas.image.paste(lines, mask=lines)
    canvas.draw = ImageDraw.Draw(canvas.image)
    for km in range(-half, half + 1):
        x, y = canvas.at(km * 1000, km * 1000)
        if 60 < x < WIDTH - 60:
            canvas.text((x, 16), f"x {km}" if km == -half + 1 else str(km), 22, INK)
        if 60 < y < WIDTH - 60:
            canvas.text((20, y), f"z {km}" if km == -half + 1 else str(km), 22, INK)


def _anchor(world, feature):
    """Where a feature's name goes: on the part of it that shows, nearest to
    its middle. A coast's goes in the sea, off the coast's first point."""
    if feature["type"] == "coast":
        x, z = feature["outline"][0] if "outline" in feature else (feature["center"][0], feature["center"][1] - feature["radius"])
        length = max((x * x + z * z) ** 0.5, 1.0)
        out = 1.0 + 700.0 / length
        return x * out, z * out
    if "arm_of" in feature:
        # The arms of a river lie close together: at their mouths there is room.
        line = next(river.line for river in world.rivers if river.feature is feature)
        return float(line[-1, courses.X]), float(line[-1, courses.Z])
    mask = world.features == terrain.feature_number(feature)
    if not mask.any():
        mask = world.covers[feature["id"]]
    if not mask.any():
        return None
    xs, zs = world.x[mask], world.z[mask]
    nearest = np.argmin((xs - xs.mean()) ** 2 + (zs - zs.mean()) ** 2)
    return float(xs[nearest]), float(zs[nearest])


class Names:
    """Puts names on a map, each where it covers no other."""

    def __init__(self, canvas):
        self.canvas = canvas
        self.taken = [(0, WIDTH - 190, 380, WIDTH)]  # the scale bar and the key
        # Where ships sail, and the arms of a river, stay clear.
        for river in canvas.world.rivers:
            shown = river.line[river.ships_from:] if river.ships_from is not None else river.line if river.arm_of else []
            for point in shown[::10]:
                self.keep(canvas.at(*point[:2]), 3 + point[courses.WIDTH] * canvas.scale / 2)

    def keep(self, at, reach):
        """Nothing goes over what is within [reach] pixels of a place."""
        self.taken.append((at[0] - reach, at[1] - reach, at[0] + reach, at[1] + reach))

    def put(self, at, lines, colour, beside=0.0, tied=True):
        """[(text, size)] over one another in the middle of [at], or [beside] so many pixels from
        it, and else as near as there is room; far away it is [tied] to it with a line."""
        width = max(_font(size).getlength(text) for text, size in lines) / 2 + 6
        height = sum(size for _, size in lines) * 0.5 + 2
        x, y = min(max(at[0], width + 50), WIDTH - width - 10), min(max(at[1], 70), WIDTH - 110)
        places = [(x + side * (width + beside), y) for side in (1, -1)] + [(x, y + side * (height + beside)) for side in (-1, 1)] if beside else []
        # Outwards in a spiral, until it is clear of the others.
        places += [(x + 7.5 * step ** 0.6 * np.cos(step * 2.399963), y + 5.0 * step ** 0.6 * np.sin(step * 2.399963)) for step in range(600)]
        for cx, cy in places:
            box = (cx - width, cy - height, cx + width, cy + height)
            if box[0] > 0 and box[2] < WIDTH and box[3] < WIDTH and all(
                    box[2] < t[0] or box[0] > t[2] or box[3] < t[1] or box[1] > t[3] for t in self.taken):
                break
        self.taken.append(box)
        if tied and math.hypot(cx - x, cy - y) > (width + height + beside if beside else 60):
            self.canvas.draw.line([at, (cx, cy)], fill=colour, width=2)
        top = box[1] + 2
        for text, size in lines:
            self.canvas.text((cx, top + size / 2), text, size, colour)
            top += size


def _feature_names(names, features, with_ids):
    """The names of [features], with their ids or, smaller, without."""
    canvas = names.canvas
    order = {"mountains": 0, "coast": 1, "lake": 2, "pass": 3}
    for feature in sorted(features, key=lambda f: (order.get(f["type"], 4), f["id"])):
        place = _anchor(canvas.world, feature)
        if place is not None:
            lines = [(feature["name"], 30), (feature["id"], 22)] if with_ids else [(feature["name"], 26)]
            names.put(canvas.at(*place), lines, NAME_COLOURS.get(feature["type"], INK), tied=with_ids)


def _all_features(canvas):
    """Every feature's name over its id, and the fixed points."""
    names = Names(canvas)
    for point in canvas.world.layout["fixed_points"]:
        canvas.point_mark(point)
        names.keep(canvas.at(*point["at"]), 12)
        names.put(canvas.at(*point["at"]), [(point["name"], 36)], MARK, 16)
    _feature_names(names, canvas.world.layout["features"], True)


def _look_of(settlement):
    """Which of SETTLEMENT_LOOKS a settlement has."""
    if settlement["kind"] == "camp":
        return "camp" if settlement["in_use"] else "camp, not in use"
    if settlement["kind"] == "grove":
        return "fairy grove" if "fairy" in settlement["people"] else "dryad grove"
    return settlement["kind"]


def _settlement_mark(draw, at, look):
    """A square for a city, a dot for a town, a tent for a camp, a leaf for a grove of dryads and a star for one of fairies."""
    (x, y), (colour, size) = at, SETTLEMENT_LOOKS[look]
    if look == "city":
        draw.rectangle([x - size, y - size, x + size, y + size], fill=colour, outline=PAPER, width=3)
        draw.rectangle([x - size / 3, y - size / 3, x + size / 3, y + size / 3], fill=PAPER)
    elif look == "town":
        draw.ellipse([x - size, y - size, x + size, y + size], fill=colour, outline=PAPER, width=3)
    elif look.startswith("camp"):
        corners = [(x, y - size), (x + size, y + 0.8 * size), (x - size, y + 0.8 * size)]
        draw.polygon(corners, fill=PAPER if "not" in look else colour, outline=colour if "not" in look else PAPER, width=3)
    elif look == "dryad grove":
        draw.polygon([(x, y - size), (x + 0.75 * size, y), (x, y + size), (x - 0.75 * size, y)], fill=colour, outline=PAPER, width=3)
    else:
        reach = [size if i % 2 == 0 else 0.4 * size for i in range(10)]
        draw.polygon([(x + r * math.sin(i * math.pi / 5), y - r * math.cos(i * math.pi / 5)) for i, r in enumerate(reach)],
                     fill=colour, outline=PAPER, width=2)


def _road(draw, places, look, paper=True):
    """A road through [places], in pixels."""
    colour, wide, dashed = ROAD_LOOKS[look]
    if not dashed:
        if paper:
            draw.line(places, fill=PAPER, width=wide + 3, joint="curve")
        draw.line(places, fill=colour, width=wide, joint="curve")
        return
    for i in range(0, len(places) - 1, 2 * ROAD_DASH):
        draw.line(places[i:i + ROAD_DASH + 1], fill=colour, width=wide)


def _look_of_road(road):
    return "climb" if road["surface"] == "mountain_path" else road["importance"]


def _roads(canvas, roads):
    """The roads, the most important ones last."""
    for look in reversed(ROAD_LOOKS):
        for road, line in roads:
            if _look_of_road(road) == look:
                # A point every 8 m, which is a pixel.
                _road(canvas.draw, [canvas.at(*point[:2]) for point in np.concatenate([line[:-1:4], line[-1:]])], look)


def _settlements(canvas):
    """The settlements with their names, a mark for each kind, and the footprint of a city; and the names of
    the land round them, but of the rivers only those for ships."""
    world, draw = canvas.world, canvas.draw
    names, all_of_them = Names(canvas), world.layout.get("settlements", [])
    order = list(SETTLEMENT_LOOKS)
    shown = sorted(all_of_them, key=lambda s: (order.index(_look_of(s)), s["id"]))
    places = [(canvas.at(*s["at"]), s["name"], _look_of(s)) for s in shown]
    # A place the ground depends on that nobody lives in, or not yet.
    lived_in = {s["id"] for s in shown}
    places += [(canvas.at(*p["at"]), p["name"], "town") for p in world.layout["fixed_points"] if p["id"] not in lived_in]
    for settlement in shown:
        if settlement["kind"] == "city":
            corners = settlement.get("outline") or [[settlement["at"][0] + settlement["radius"] * math.cos(i * math.pi / 32),
                                                      settlement["at"][1] + settlement["radius"] * math.sin(i * math.pi / 32)] for i in range(64)]
            draw.line([canvas.at(*corner) for corner in corners + corners[:1]], fill=MARK, width=3)
    for at, _, look in places:
        _settlement_mark(draw, at, look)
        names.keep(at, SETTLEMENT_LOOKS[look][1] + 2)
    count = {look: sum(place[2] == look for place in places) for look in order}
    lines = [(look, f"{look} ({count[look]})") for look in order if count[look]]
    of_roads = [look for look in ROAD_LOOKS if any(_look_of_road(road) == look for road, _ in canvas.roads)]
    box = (WIDTH - 330, WIDTH - 40 - 44 * len(lines), WIDTH - 40, WIDTH - 24)
    # Above what ships_key() draws: in the other corner it would cover the roads there.
    road_box = (44, WIDTH - 204 - 16 - 44 * len(of_roads), 60 + 2000 * canvas.scale + 60, WIDTH - 204)
    names.taken += [box, road_box] if of_roads else [box]
    for at, name, look in places:
        colour, size = SETTLEMENT_LOOKS[look]
        names.put(at, [(name, NAME_SIZES[look.split(",")[0]])], colour, size + 3)
    _feature_names(names, [f for f in world.layout["features"] if f["type"] != "river" or "ships_from" in f], False)
    # The highest place of each way up into the mountains has its name.
    tops = {}
    for road, line in canvas.roads:
        if "name" in road:
            tops[road["name"]] = max([tops.get(road["name"], (-math.inf,))] + [(point[2], *point[:2]) for point in line.tolist()])
    for name, (_, *at) in sorted(tops.items()):
        names.put(canvas.at(*at), [(name, 22)], NAME_COLOURS["pass"], 8)
    draw.rectangle(box, fill=PAPER, outline=INK)
    for i, (look, text) in enumerate(lines):
        y = box[1] + 30 + 44 * i
        _settlement_mark(draw, (box[0] + 34, y), look)
        draw.text((box[0] + 68, y), text, font=_font(28), fill=INK, anchor="lm")
    if of_roads:
        draw.rectangle(road_box, fill=PAPER, outline=INK)
    for i, look in enumerate(of_roads):
        y = road_box[1] + 30 + 44 * i
        _road(draw, [(road_box[0] + 16 + 3 * step, y) for step in range(24)], look, False)
        draw.text((road_box[0] + 102, y), ROAD_NAMES[look], font=_font(28), fill=INK, anchor="lm")


def write_previews(world, out, brooks=(), roads=(), docs_images=None, ponds=()):
    """[brooks] are the lines of those of the detailed ground, [ponds] the places in the water of each of its small lakes, x and z, with how far apart those are, and [roads] what is known of each road there and its line, if that is built. The two maps with
    names go into the folder [docs_images] too."""
    relief = Canvas(world, _relief(world), brooks, ponds)
    relief.scale_bar()
    relief.ships_key()
    relief.image.save(os.path.join(out, "relief.png"))
    biomes = Canvas(world, _biomes(world), brooks, ponds)
    _legend(biomes)
    biomes.scale_bar()
    biomes.ships_key()
    for point in world.layout["fixed_points"]:
        biomes.point_mark(point)
    biomes.image.save(os.path.join(out, "biomes.png"))
    # Between the two: the ground's shape, with the biomes' colours in it.
    ground = 0.45 * _relief(world) + 0.55 * _biomes(world)
    for name, draw in (("overview", _settlements), ("features", _all_features)):
        picture = Canvas(world, ground, brooks, ponds)
        _grid(picture)
        picture.roads = roads if name == "overview" else ()
        _roads(picture, picture.roads)
        draw(picture)
        picture.scale_bar()
        picture.ships_key()
        picture.image.save(os.path.join(out, name + ".png"))
        if docs_images:
            picture.image.resize((DOCS_WIDTH, DOCS_WIDTH), Image.LANCZOS).save(
                os.path.join(docs_images, f"world_{name}.jpg"), quality=88)

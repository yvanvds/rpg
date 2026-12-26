"""The pictures of the world map (build_world.py): shaded relief, biomes with a
legend, and an overview that names every feature."""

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
    def __init__(self, world, colours, brooks=()):
        self.world, self.image = world, _image(colours)
        self.draw = ImageDraw.Draw(self.image)
        self.scale = WIDTH / world.layout["size"]
        self._brooks(brooks)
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
        self.draw.text(xy, text, font=_font(size), fill=fill, anchor=anchor, stroke_width=3, stroke_fill=PAPER)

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


def _names(canvas):
    """Every feature's name over its id, each where it covers no other."""
    taken = []
    for point in canvas.world.layout["fixed_points"]:
        canvas.point_mark(point)
        x, y = canvas.at(*point["at"])
        canvas.text((x - 16, y), point["name"], 36, MARK, "rm")
        taken += [canvas.draw.textbbox((x - 16, y), point["name"], font=_font(36), anchor="rm"), (x - 12, y - 12, x + 12, y + 12)]
    # Where ships sail, and the arms of a river, stay clear.
    for river in canvas.world.rivers:
        shown = river.line[river.ships_from:] if river.ships_from is not None else river.line if river.arm_of else []
        for point in shown[::10]:
            (x, y), wide = canvas.at(*point[:2]), 3 + point[courses.WIDTH] * canvas.scale / 2
            taken.append((x - wide, y - wide, x + wide, y + wide))
    taken.append((0, WIDTH - 190, 380, WIDTH))  # the scale bar and the key
    order = {"mountains": 0, "coast": 1, "lake": 2, "pass": 3}
    for feature in sorted(canvas.world.layout["features"], key=lambda f: (order.get(f["type"], 4), f["id"])):
        place = _anchor(canvas.world, feature)
        if place is None:
            continue
        x, y = canvas.at(*place)
        width = max(_font(30).getlength(feature["name"]), _font(22).getlength(feature["id"])) / 2 + 6
        x = min(max(x, width + 50), WIDTH - width - 10)
        y = min(max(y, 70), WIDTH - 110)
        for step in range(400):
            # Outwards in a spiral, until it is clear of the others.
            angle, away = step * 2.399963, 5.0 * step ** 0.6
            cx, cy = x + away * 1.5 * np.cos(angle), y + away * np.sin(angle)
            box = (cx - width, cy - 24, cx + width, cy + 32)
            if box[3] < WIDTH and all(box[2] < t[0] or box[0] > t[2] or box[3] < t[1] or box[1] > t[3] for t in taken):
                break
        taken.append(box)
        colour = NAME_COLOURS.get(feature["type"], INK)
        if (cx - x) ** 2 + (cy - y) ** 2 > 60 ** 2:
            canvas.draw.line([(x, y), (cx, cy)], fill=colour, width=2)
        canvas.text((cx, cy - 8), feature["name"], 30, colour)
        canvas.text((cx, cy + 18), feature["id"], 22, colour)


def write_previews(world, out, brooks=(), docs_image=None):
    """[brooks] are the lines of those of the detailed ground, if that is built."""
    relief = Canvas(world, _relief(world), brooks)
    relief.scale_bar()
    relief.ships_key()
    relief.image.save(os.path.join(out, "relief.png"))
    biomes = Canvas(world, _biomes(world), brooks)
    _legend(biomes)
    biomes.scale_bar()
    biomes.ships_key()
    for point in world.layout["fixed_points"]:
        biomes.point_mark(point)
    biomes.image.save(os.path.join(out, "biomes.png"))
    # Between the two: the ground's shape, with the biomes' colours in it.
    overview = Canvas(world, 0.45 * _relief(world) + 0.55 * _biomes(world), brooks)
    _grid(overview)
    _names(overview)
    overview.scale_bar()
    overview.ships_key()
    overview.image.save(os.path.join(out, "overview.png"))
    if docs_image:
        overview.image.resize((DOCS_WIDTH, DOCS_WIDTH), Image.LANCZOS).save(docs_image, quality=88)

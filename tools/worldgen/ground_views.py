"""The pictures of the detailed ground (build_ground.py): its relief, with the
water in it, and how steep it is."""

import os

import numpy as np
from PIL import Image, ImageDraw

import grids
import render
import streams

# Degrees: green can be walked easily, yellow to orange up to 45 just so, and
# red not at all.
SLOPE_COLOURS = [(0, (236, 240, 226)), (24.9, (112, 160, 96)), (25, (246, 214, 110)), (44.9, (222, 128, 52)),
                 (45, (178, 34, 38)), (75, (70, 8, 24))]
WHOLE_PIXEL = 8.0  # metres a pixel in the pictures of the whole world
NOT_BUILT = (90, 90, 90)


def _light(height, pixel):
    """Light from the north-west: 1 on level ground."""
    south, east = np.gradient(height, pixel)
    light = (0.5 * east + 0.5 * south + 0.7071) / np.sqrt(east * east + south * south + 1.0)
    return np.clip(0.35 + 0.65 * light / 0.7071, 0.25, 1.4)[..., None]


def relief(height, water_level, sea_level, pixel):
    """[water_level] is Waters.level_at() there."""
    above = height - sea_level
    colours = render._ramp(above, render.LAND_COLOURS) * _light(height, pixel)
    wet = height < water_level
    colours[wet] = render.WATER_COLOUR
    sea = wet & (water_level == sea_level)
    colours[sea] = render._ramp(np.minimum(above[sea], 0.0), render.SEA_COLOURS)
    return colours


def slope(height, pixel):
    south, east = np.gradient(height, pixel)
    return render._ramp(np.degrees(np.arctan(np.hypot(south, east))), SLOPE_COLOURS)


def _image(colours):
    return Image.fromarray(np.clip(colours, 0, 255).astype(np.uint8), "RGB")


def _draw_streams(draw, lines, grid, least=0.0):
    """The brooks that are [least] metres wide or more, as wide as they are, but a pixel at least."""
    last = grid.count * grid.pixel
    for line in lines:
        x, z, width = line[:, streams.X] - grid.x0, line[:, streams.Z] - grid.z0, line[:, streams.WIDTH]
        if x.max() < 0 or z.max() < 0 or x.min() > last or z.min() > last:
            continue
        for wide in range(1, round(width.max() / grid.pixel) + 2):
            here = np.flatnonzero((np.maximum(np.rint(width / grid.pixel), 1) == wide) & (width >= least))
            if len(here):
                part = np.s_[here[0]:here[-1] + 2]
                draw.line(list(zip(x[part] / grid.pixel, z[part] / grid.pixel)), fill=render.BROOK_COLOUR, width=wide)


def _draw_ponds(draw, ponds, grid):
    """The small lakes: [ponds] as render.write_previews() has them."""
    last = grid.count * grid.pixel
    for places, pixel in ponds:
        at = places - [grid.x0, grid.z0]
        if (at.max(axis=0) > 0).all() and (at.min(axis=0) < last).all():
            for x, z in at:
                draw.rectangle([(x - pixel / 2) / grid.pixel, (z - pixel / 2) / grid.pixel, (x + pixel / 2) / grid.pixel, (z + pixel / 2) / grid.pixel], fill=render.BROOK_COLOUR)


def write_tile(path, height, grid, waters, lines, ponds=()):
    """The relief of a tile and its slope, side by side, a pixel for each height. [lines] are those of the brooks, and [ponds] the small lakes."""
    ground = _image(relief(height, waters.level_at(grid), waters.sea_level, grid.pixel))
    _draw_streams(ImageDraw.Draw(ground), lines, grid)
    _draw_ponds(ImageDraw.Draw(ground), ponds, grid)
    _image(np.hstack([np.asarray(ground, float), slope(height, grid.pixel)])).save(path, quality=88)


def write_whole(tiles, waters, lines, ponds=()):
    """relief.jpg and slope.jpg of all the tiles there are, with their names."""
    grid = grids.Grid(-tiles.size / 2, -tiles.size / 2, WHOLE_PIXEL, round(tiles.size / WHOLE_PIXEL) + 1)
    height = tiles.read(grid)
    missing = np.isnan(height)
    height = np.where(missing, waters.sea_level, height)
    pictures = {"relief": relief(height, waters.level_at(grid), waters.sea_level, WHOLE_PIXEL), "slope": slope(height, WHOLE_PIXEL)}
    for name, colours in pictures.items():
        colours[missing] = NOT_BUILT
        image = _image(colours)
        draw = ImageDraw.Draw(image, "RGBA")
        if name == "relief":
            _draw_streams(draw, lines, grid)
            _draw_ponds(draw, ponds, grid)
        step = round(tiles.side / WHOLE_PIXEL)
        for tile in tiles.names():
            column, row = tiles.place(tile)
            x, y = column * step, row * step
            draw.rectangle([x, y, x + step, y + step], outline=(*render.INK, 70))
            draw.text((x + 6, y + 2), tile, font=render._font(24), fill=render.INK, stroke_width=2, stroke_fill=render.PAPER)
        image.save(os.path.join(tiles.folder, name + ".jpg"), quality=90)

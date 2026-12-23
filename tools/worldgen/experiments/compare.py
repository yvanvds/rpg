"""The numbers and the pictures of the comparison (detail.py compare, #246)."""

import json
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

import ground
import render
import views
from detail import OUT, load

DOCS = os.path.join(ground.REPO, "docs", "images")
LABELS = {"c": "C. Coarse map + noise", "b": "B. Erosion", "a-8": "A. Diffusion, squeezed 3.75x",
          "a-16": "A. Diffusion, squeezed 7.5x", "a-32": "A. Diffusion, squeezed 15x",
          "a-16-layout": "A. 7.5x, on our layout"}
STREAM = 1e6  # m2: what drains through a pixel that counts as a river
HOLLOW = 2.0  # metres: a deeper hollow stops the water
NEAR = 48.0  # metres: water that runs this near a river of the coarse map follows it


def slopes(height, pixel):
    south, east = np.gradient(height, pixel)
    return np.degrees(np.arctan(np.hypot(south, east)))


def walkable(degrees, land):
    return {f"under_{limit}": round(100 * float((degrees[land] < limit).mean()), 1) for limit in (25, 45)}


def measure(world, height, reference):
    """[height] is the whole world at WHOLE_PIXEL; [reference] is the coarse
    map there."""
    p, area = ground.WHOLE_PIXEL, ground.whole(ground.WHOLE_PIXEL)
    ours, land = reference["land"], height > world.sea_level
    both = ours & land
    smooth = [ndimage.gaussian_filter(np.maximum(h, 0.0), 100.0 / p) for h in (height, reference["height"])]
    gap = (smooth[0] - smooth[1])[ours]
    edges = [m ^ ndimage.binary_erosion(m) for m in (land, ours)]
    shift = ndimage.distance_transform_edt(~edges[1])[edges[0]] * p
    high = [s > world.layout["rock_above"] for s in smooth]
    facts = {
        "layout": {
            "height_gap_m": round(float(np.sqrt((gap ** 2).mean())), 1),
            "height_match": round(float(np.corrcoef(smooth[0][ours], smooth[1][ours])[0, 1]), 3),
            "land_overlap": round(float(both.sum() / (ours | land).sum()), 3),
            "coast_shift_m": round(float(np.median(shift))),
            "high_ground_overlap": round(float((high[0] & high[1]).sum() / max((high[0] | high[1]).sum(), 1)), 3),
            "highest_m": round(float(height.max())),
        },
        "walkable_8m": walkable(slopes(height, p), land),
    }
    # The lakes: which part of each would hold water? A river's bed at the
    # shore is full of water, so it does not drain the lake.
    full = np.where(reference["river_near"], np.maximum(height, np.minimum(reference["river_level"], height + 2.5)), height)
    filled, _ = ground.flood(full.astype(np.float32), ~land, False)
    wet = filled - height > 0.5
    facts["lakes_wet"] = {lake["id"]: round(100 * float(wet[(reference["water"] == i) & (reference["water"] > 0)].mean()))
                          for i, lake in enumerate(world.lakes, 1)}
    # The rivers. A lake of the layout may end one, wherever this ground has it.
    ends = ~land | (reference["water"] > 0)
    filled, order = ground.flood(height.astype(np.float32), ends, False)
    down, drained = ground.run_water(filled, ends)
    stopped = (filled - height > HOLLOW).ravel()
    for cell in order:  # from the ends up
        if down[cell] >= 0:
            stopped[cell] |= stopped[down[cell]]
    streams = (drained.reshape(height.shape) * p * p > STREAM) & ~ends
    named = reference["river"] & ~ends
    # Water let go at the source of each river, or 50 m past the shore of the
    # lake it comes out of: how much of the river does it follow?
    follows, shore = {}, ndimage.distance_transform_edt(reference["water"] <= 0) * p < 50.0
    for river, points in ground.river_lines(world).items():
        at = ((points[:, :2] + ground.SIZE / 2) // p).astype(int)
        at = at[~(ends | shore)[at[:, 1], at[:, 0]]]
        if not len(at):
            follows[river] = 0  # it is all under the sea
            continue
        cell, path = at[0][1] * height.shape[1] + at[0][0], np.zeros(height.shape, bool)
        while cell >= 0:
            path.flat[cell] = True
            cell = down[cell]
        far = ndimage.distance_transform_edt(~path) * p
        follows[river] = round(100 * float((far[at[:, 1], at[:, 0]] <= NEAR).mean()))
    around = ndimage.percentile_filter(height[::2, ::2], 50, size=round(400 / p / 2) | 1).repeat(2, 0).repeat(2, 1)
    facts["rivers"] = {
        "drains_without_hollows": round(100 * float((~stopped.reshape(height.shape))[land & ~ends].mean()), 1),
        "follows_the_layout": follows,
        "stream_below_ground_m": round(float(np.median((around - height)[streams])), 1),
        "layout_river_below_ground_m": round(float(np.median((around - height)[named])), 1),
    }
    return facts, streams


def references(world):
    area, coarse = ground.whole(ground.WHOLE_PIXEL), ground.whole(ground.COARSE)
    distance, level = ground.river_field(world, area, 40.0)
    return {
        "height": ground.sample(world.height.astype(np.float32), coarse, area),
        "land": world.land.repeat(2, 0).repeat(2, 1),
        "water": np.where(world.land, world.water, 0).repeat(2, 0).repeat(2, 1),
        "river": distance <= 6.0,
        "river_near": distance <= 16.0,
        "river_level": level,
    }


def _font(size):
    return ImageFont.truetype(render.FONT, size)


def sheet(path, columns, rows, width, heading=44):
    """[rows] are (label, pictures); every picture is scaled to [width]."""
    pictures = [[p.resize((width, round(p.height * width / p.width)), Image.LANCZOS) for p in row[1]] for row in rows]
    gap, tall = 8, [max(p.height for p in row) for row in pictures]
    side = len(columns) * (width + gap) + gap
    out = Image.new("RGB", (side, sum(tall) + (heading + gap) * len(rows) + (heading if any(columns) else 0) + gap), render.PAPER)
    draw, y = ImageDraw.Draw(out), 4
    if any(columns):
        for i, column in enumerate(columns):
            draw.text((gap + i * (width + gap) + width / 2, y + heading / 2), column, font=_font(26), fill=render.INK, anchor="mm")
        y += heading
    for (label, _), row, height in zip(rows, pictures, tall):
        labels = label if isinstance(label, list) else [label]
        for i, text in enumerate(labels):
            draw.text((gap + 4 + i * (width + gap), y + heading / 2), text, font=_font(30), fill=render.INK, anchor="lm")
        y += heading
        for i, picture in enumerate(row):
            out.paste(picture, (gap + i * (width + gap), y))
        y += height + gap
    os.makedirs(os.path.dirname(path), exist_ok=True)
    out.save(path, quality=80, optimize=True)
    print("wrote", path, f"{os.path.getsize(path) / 1024:.0f} KB")


def compare(ways, docs):
    world = ground.coarse_world()
    reference = references(world)
    facts, overview, details = {}, {}, {name: {} for name in ground.CROPS}
    pictures = os.path.join(OUT, "pictures")
    os.makedirs(pictures, exist_ok=True)
    for way in ways:
        height = load(way, "whole")
        height = ground.block_mean(height, height.shape[0] // round(ground.SIZE / ground.WHOLE_PIXEL)) \
            if height.shape[0] > 2048 else height
        facts[way], streams = measure(world, height, reference)
        with open(os.path.join(OUT, way, "run.json"), encoding="utf-8") as f:
            facts[way]["run"] = json.load(f)
        overview[way] = views.whole_map(world, height, streams, reference)
        overview[way].save(os.path.join(pictures, f"whole_{way}.png"))
        facts[way]["walkable"] = {}
        for name in ground.CROPS:
            crop, area = load(way, name), ground.crop(name, 1.0)
            for pixel in (1, 2):
                at = ground.block_mean(crop, pixel)
                facts[way]["walkable"][f"{name}_{pixel}m"] = walkable(slopes(at, pixel), at > world.sea_level)
                made = [views.relief(world, at, area.at(float(pixel))), views.slope_map(slopes(at, pixel))]
                for kind, picture in zip(("relief", "slope"), made):
                    picture.save(os.path.join(pictures, f"{name}_{pixel}m_{kind}_{way}.png"))
            view = views.perspective(world, crop, area, height, name)
            view.save(os.path.join(pictures, f"{name}_view_{way}.png"))
            details[name][way] = [*made, view]
        print(way, json.dumps(facts[way]), flush=True)
    with open(os.path.join(OUT, "facts.json"), "w", encoding="utf-8") as f:
        json.dump(facts, f, indent=1)
        f.write("\n")

    def path(name):
        return os.path.join(DOCS if docs else pictures, f"terrain_detail_{name}.jpg")

    chunks = [ways[i:i + 3] for i in range(0, len(ways), 3)]
    sheet(path("overview"), [""] * min(3, len(ways)), [([LABELS[w] for w in c], [overview[w] for w in c]) for c in chunks], 560)
    for name, found in details.items():
        pairs = [ways[i:i + 2] for i in range(0, len(ways), 2)]
        sheet(path(name), ["shaded relief", "slope"] * min(2, len(ways)),
              [([t for w in p for t in (LABELS[w], "")], [picture for w in p for picture in found[w][:2]]) for p in pairs], 400)
        sheet(path(name + "_view"), ["", ""], [([LABELS[w] for w in p], [found[w][2] for w in p]) for p in pairs], 780)

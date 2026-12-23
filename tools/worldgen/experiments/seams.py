"""Can the ground be made in tiles (detail.py seams, #246)? The baseline and
erosion make two tiles beside each other that meet in the middle of a crop,
each on its own, and the two are compared over a strip both of them made.
Terrain Diffusion is loaded again and asked for the crop alone, which is
compared with the same pixels made as part of the whole."""

import gc
import json
import os

import numpy as np

import ground
from detail import DIFFUSION, OUT, SKETCH_NOISE, load

STRIP = 32.0  # metres both tiles make


def check(ways):
    world, found = ground.coarse_world(), {}
    for way in ways:
        if way.endswith("-layout"):
            continue  # The same as the way it is made from: the filter is local.
        for name in ground.CROPS:
            area = ground.crop(name, 1.0)
            if way in DIFFUSION:
                import diffusion
                model = diffusion.Model(world, *DIFFUSION[way], SKETCH_NOISE)
                whole, p = load(way, "whole"), model.pixel
                r0, c0 = round((area.z0 + ground.SIZE / 2) / p), round((area.x0 + ground.SIZE / 2) / p)
                n = round(area.side / p)
                gap = np.abs(model.heights(r0, c0, r0 + n, c0 + n) - whole[r0:r0 + n, c0:c0 + n])
                # A new model for each crop, so that nothing is left from the
                # one before; two or more don't fit on the GPU.
                del model
                gc.collect()
                diffusion.torch.cuda.empty_cache()
            else:
                # Two tiles of the crop's size, which meet in its middle.
                tiles = []
                for x0 in (area.x0 - area.side / 2 + STRIP / 2, area.x0 + area.side / 2 - STRIP / 2):
                    tile = ground.Area(x0, area.z0, area.side, 1.0)
                    if way == "b":
                        import erosion
                        tiles.append(erosion.part(world, load(way, "whole"), tile))
                    else:
                        tiles.append(ground.sample(world.height.astype(np.float32), ground.whole(ground.COARSE), tile)
                                      + ground.fine_noise(world, tile, 32.0))
                width = round(STRIP)
                gap = np.abs(tiles[0][:, -width:] - tiles[1][:, :width])
            found.setdefault(way, {})[name] = {"typical_m": round(float(np.sqrt((gap ** 2).mean())), 3),
                                               "p99_m": round(float(np.percentile(gap, 99)), 3),
                                               "worst_m": round(float(gap.max()), 3)}
            print(way, name, found[way][name], flush=True)
    path = os.path.join(OUT, "seams.json")
    before = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {}
    with open(path, "w", encoding="utf-8") as f:
        json.dump(before | found, f, indent=1)

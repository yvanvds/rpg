"""Way A: Terrain Diffusion (detail.py, #246), with the 30 m model.

The model knows the real earth: one pixel is 30 m, and it is told what to make
by a sketch of 7.68 km a cell, its mean height and climate. The continent is
[cells] such cells wide, so it comes out 256 pixels a cell and is squeezed:

    cells   the model's world   game metres a pixel   squeezed
    8       61 km               8                     3.75 times
    16      123 km              4                     7.5 times
    32      246 km              2                     15 times

[rise] is how many times higher the model's world is than the game's. When it
is the same as the squeeze, the slopes are those of the model.
"""

import os
import sys
import types

import numpy as np
import torch
from scipy import ndimage

import ground
from ground import COARSE

MODEL = "xandergos/terrain-diffusion-30m"
REVISION = "9ef8030cb805b433b98ec25c5dddefbac07a9e26"
CODE = os.environ.get("RPG_TERRAIN_DIFFUSION", os.path.expanduser("~/.cache/rpg-worldgen/terrain-diffusion"))
PIXELS_PER_CELL = 256
EDGE = 64  # cells of open sea round the sketch, as in the project's tiff_export.py


def _pipeline_class():
    # The project's noise for a random world needs pyfastnoiselite (no build
    # for this Python) and the WorldClim data. All five channels of the sketch
    # are ours, so that code never runs, and stands in here as an empty module.
    stand_in = types.ModuleType("pyfastnoiselite.pyfastnoiselite")
    stand_in.FastNoiseLite = stand_in.NoiseType = stand_in.FractalType = None
    sys.modules.setdefault("pyfastnoiselite", types.ModuleType("pyfastnoiselite"))
    sys.modules.setdefault("pyfastnoiselite.pyfastnoiselite", stand_in)
    sys.path.insert(0, CODE)
    from terrain_diffusion.inference import world_pipeline
    world_pipeline.make_synthetic_map_factory = lambda **_: None
    return world_pipeline.WorldPipeline


def sketch(world, cells, rise):
    """The five channels the model wants, in the units it uses inside."""
    times = world.size // cells
    height = ground.block_mean(world.height, times) * rise
    desert = ground.block_mean((world.biome == ground.terrain.BIOME["desert"]).astype(float), times)
    north = np.linspace(1.0, 0.0, cells)[:, None]
    warmth = 14.0 - 6.0 * north + 10.0 * desert - 0.0065 * np.maximum(height, 0.0)
    return {
        0: height,  # metres
        1: warmth,  # mean temperature, degrees
        2: np.full_like(height, 600.0),  # how much it varies, degrees * 100
        3: 1000.0 - 850.0 * desert,  # rain in mm a year
        4: 25.0 + 40.0 * desert,  # how much that varies, %
    }


class Model:
    def __init__(self, world, cells, rise, sketch_noise):
        """[sketch_noise] is for the sketch's height: see detail.SKETCH_NOISE."""
        from huggingface_hub import snapshot_download
        self.cells, self.rise = cells, rise
        self.pixel = ground.SIZE / cells / PIXELS_PER_CELL
        pipeline = _pipeline_class().from_pretrained(
            snapshot_download(MODEL, revision=REVISION), seed=world.seed, latents_batch_size=[1, 2, 4, 8],
            torch_compile=False, dtype=None, caching_strategy="direct", cache_limit=4 * 1024 ** 3)
        pipeline.to("cuda")
        pipeline.kwargs["cond_snr"] = [sketch_noise, 0.2, 0.2, 0.2, 0.2]
        # "Periodic" only so that nothing is left to its own noise.
        pipeline.set_periodic_conditioning_imports(
            {channel: np.pad(values, EDGE, mode="edge") for channel, values in sketch(world, cells, rise).items()})
        pipeline.bind()
        self.pipeline = pipeline

    def heights(self, r0, c0, r1, c1):
        """Game metres, for pixels of the whole map (row 0 in the north)."""
        out = np.empty((r1 - r0, c1 - c0), np.float32)
        step, edge = 1024, EDGE * PIXELS_PER_CELL
        with torch.no_grad():
            for r in range(r0, r1, step):
                for c in range(c0, c1, step):
                    rr, cc = min(r + step, r1), min(c + step, c1)
                    part = self.pipeline.get(r + edge, c + edge, rr + edge, cc + edge, with_climate=False)["elev"]
                    out[r - r0:rr - r0, c - c0:cc - c0] = part.numpy() / self.rise
        return out

    def whole_world(self):
        n = self.cells * PIXELS_PER_CELL
        return self.heights(0, 0, n, n)


def part(world, height, area):
    """[area] in full detail: the model's pixels, and fine noise below them."""
    source = ground.whole(ground.SIZE / height.shape[0])
    return ground.sample(height, source, area) + ground.fine_noise(world, area, 2 * source.pixel)


def with_layout(world, height, reach):
    """The model's detail on our layout: everything wider than about [reach]
    metres comes from the coarse map, everything smaller from the model."""
    area = ground.whole(ground.SIZE / height.shape[0])
    ours = ground.sample(world.height.astype(np.float32), ground.whole(COARSE), area)
    return ours + height - ndimage.gaussian_filter(height, reach / area.pixel, mode="nearest")

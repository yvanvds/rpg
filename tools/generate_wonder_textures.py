#!/usr/bin/env python3
"""Makes the texture of the ice and of the inside of the crystals (#419; docs/design/trees-and-foliage.md, "Mushrooms, crystals and ice"), in
assets/wonders/textures/, out of a CC0 scan of ambientCG.

    tools/generate_wonder_textures.py             # if it is missing or draft
    tools/generate_wonder_textures.py --only ice
    godot --headless --import

It is ice_albedo.webp, a tile of clear, dark ice with the white cracks in it, in grey: ice.gdshader and crystal.gdshader give it its colour; and ice_normal.webp.

The scan is downloaded once, to the cache of tools/generate_grounds.py, and checked against its SHA-256. It needs numpy and Pillow. Rules for --only,
--all, --force and the manifest: tools/blender/asset_manifest.py.
"""

import argparse
import io
import os
import sys
import zipfile

import numpy as np
from PIL import Image

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "tools"))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import asset_manifest  # noqa: E402
import generate_fallen_scans as fallen  # noqa: E402
import generate_grounds as grounds  # noqa: E402

PROG = "generate_wonder_textures.py"
OUT = "res://assets/wonders/textures/"
# Of each texture the scan (ambientcg.com/a/<scan>, by Lennart Demes, CC0) and the SHA-256 of its zip.
SCANS = {"ice": ("Ice004", "1a6772c5de0cb7bc634757f008b1b0dba8cad80fbd668fb42f253475cd4a650a")}


def files(name):
    return [f"{OUT}{name}_{kind}.webp" for kind in ("albedo", "normal")]


def make(name):
    scan, digest = SCANS[name]
    with zipfile.ZipFile(grounds.download(f"{grounds.ZIP_URL}{scan}_1K-JPG.zip", f"{scan}_1K-JPG.zip", digest)) as packed:
        colours, normals = (np.asarray(Image.open(io.BytesIO(packed.read(f"{scan}_1K-JPG_{kind}.jpg"))).convert("RGB"), np.float64) / 255.0 for kind in ("Color", "NormalGL"))
    light = colours @ fallen.GREY
    low, high = np.percentile(light, (1, 99))
    grey = np.clip((light - low) / (high - low), 0.0, 1.0)
    for res, values, quality, params in zip(files(name), (np.repeat(grey[..., None], 3, axis=2), normals), (84, 86), ({}, {"compress/normal_map": 1})):
        Image.fromarray(np.rint(values * 255.0).astype(np.uint8)).save(asset_manifest.abs_path(res), quality=quality, method=6)
        fallen.write_import(res, params)
    return scan


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the texture of the ice from a CC0 scan.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {name: files(name) for name in SCANS}
    os.makedirs(asset_manifest.abs_path(OUT), exist_ok=True)
    for name in manifest.select(PROG, owned, args):
        scan = make(name)
        manifest.record(owned[name], asset_manifest.tool_path(__file__), {"source": "https://ambientcg.com/a/" + scan, "licence": "CC0"})
        print(f"{PROG}: made {name}", flush=True)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Makes the textures of the dead wood and the boulders (#400; docs/design/trees-and-foliage.md, "Dead wood and boulders"), in
assets/fallen/textures/ out of CC0 scans, and fetches the scanned models that tools/generate_fallen.gd makes them from.

    tools/generate_fallen_scans.py                 # those that are missing or draft
    tools/generate_fallen_scans.py --only rocks_a  # one of them (repeatable)
    godot --headless --import

Each is <id>_albedo.webp and <id>_normal.webp:

- rocks_a and rocks_b: several boulders each;
- stump_a, stump_b, log and limb: one model each;
- wood: a tile of bare, weathered wood along the grain (downwards), for where a trunk broke.

The scans (SCANS) are downloaded once, to the cache of tools/generate_grounds.py, and checked against their SHA-256. How each is
restyled is in LOOKS: its colours go some way towards those of the forest, and what is finer than a hand is calmed.

It needs numpy and Pillow. Rules for --only, --all, --force and the manifest: tools/blender/asset_manifest.py.
"""

import argparse
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "tools"))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import asset_manifest  # noqa: E402
import generate_grounds as grounds  # noqa: E402

PROG = "generate_fallen_scans.py"
OUT = "res://assets/fallen/textures/"
URL = "https://dl.polyhaven.org/file/ph-assets/Models/"
GREY = np.array([0.2126, 0.7152, 0.0722])

# Of each model of Poly Haven (polyhaven.com/a/<name>): how large its pictures are, and the SHA-256 of its .gltf, its .bin, its colours and its
# normals. All are CC0, as their pages say (read on 2026-12-28).
SCANS = {
    "rock_moss_set_01": ("4k", "794beaf2f4dc0ab155114f286049dc912a8f3287520965ca8bf6bb0d821ae3e2", "de8360e6175879aaf02c171911069cf5f1852547f9ca7f10e440085dbcc3315e",
                         "4e817cf019ed58454773beeea2e45066860267fffc9fc32b46c9dd883c56a730", "0abdb7876a3215e4428656e020ca3955c698e3fc932c64976ddb6e12deba066b"),
    "rock_moss_set_02": ("4k", "d17cf3d4ea94bdc5007b249cdc2f42c8525cf312043a90c6762361ef5c03fd4a", "2df9d8eaaca4207529b0f613d4886d3962d0b9ffc0cdfd2bc4bf35dbcd391cb5",
                         "c605c4b3d2cdf92eb4a4b65d825b7ec27d6e6e138a77849de50948bc485710be", "db381487b6b52dce6bd73235dd1d943d0da1b75791714b1a3686bf08eaedf4b1"),
    "tree_stump_01": ("2k", "9fd1a672738ce1023318b9af829ccc725bb05ddcf38ff2de905a66f42d8f5143", "b4d9ca70b3c908c4a638fbd6a23ed96c84055bbbf14cf44b89e31ad59fa21e0a",
                      "77d5238bc40168bcff0833dcf6510aecea4a2b6746968fed7879c5ca7864e6f5", "2cf395f2779c9e3dfab96088af1384573ecc3f36edbd5ccae8dfe26577c969b0"),
    "tree_stump_02": ("2k", "8f4bcbde5650e357b231e68ca2dfa7e7f353d0705ce5c80fd916bfbd58eecc7e", "db5e85d08beb889f0cc5be3b9bdfbcb1ae6df47e8e242af3c355766422f49d1d",
                      "8078862e35578a8f7ea1e82072cb7e6f5d7f137290c2d0da6c783b3080a782b0", "e59283307ef698f9a43e95db5493d98b2b03b5b90682d9bb6158c4187f6154ab"),
    "dead_tree_trunk": ("2k", "63133e2cd4c8c9d08114ef158284403ba4fad802b7f1162f73a8323b509a1b53", "c1ac6b3195246e8647a28eee2fbfdd4712a045c7cf2dcb4f5abcc2d40a446ca6",
                        "57b3f04a2b9b1017abfefbbca1b5d4f5421960fefd964a0b9dd4036be4d58d0c", "9447959386aa3ee0e3552bd095c3dbbcb13c58cc6a87cb4b51cc4517b695040c"),
    "dead_tree_trunk_02": ("2k", "47699d11f00d22d5f87f8776f94c9f2516f839a0de9c5da80126b355200edd42", "2b1b7ca07d98396ddc1987e367dcff9734df16b62e997c14837512d134687ded",
                           "d5b928c12885249e5a5fbe13619ac9693a67f6196137cc9eadedd5a6b90a87de", "c01134451c6610e3c9225f16d8da2080b0eaba4df137e2bf1a7980d7ce417f35"),
}

# "box": the part of the picture that is used, from its left and top to its right and bottom, 0 to 1; "size": in pixels.
# "colour": what the colour goes towards, "own" how much it keeps of its own; "light": the mean it gets. "tile": it repeats.
LOOKS = {
    "rocks_a": dict(scan="rock_moss_set_01", box=(0, 0, 1, 2 / 3), size=(2048, 1364), colour=(0.40, 0.39, 0.34), own=0.45, light=0.36),
    "rocks_b": dict(scan="rock_moss_set_02", box=(0, 0, 1, 2 / 3), size=(2048, 1364), colour=(0.40, 0.39, 0.34), own=0.6, light=0.36),
    "stump_a": dict(scan="tree_stump_01", box=(0, 0, 1, 1), size=(1024, 1024), colour=(0.36, 0.28, 0.2), own=0.75, light=0.33),
    "stump_b": dict(scan="tree_stump_02", box=(0, 0, 1, 1), size=(1024, 1024), colour=(0.36, 0.28, 0.2), own=0.75, light=0.31),
    "log": dict(scan="dead_tree_trunk", box=(0, 0, 1, 1), size=(1024, 1024), colour=(0.36, 0.3, 0.23), own=0.8, light=0.27),
    "limb": dict(scan="dead_tree_trunk_02", box=(0, 0, 1, 1), size=(1024, 1024), colour=(0.38, 0.32, 0.25), own=0.65, light=0.34),
    "wood": dict(scan="dead_tree_trunk", box=(0.02, 0.45, 0.4, 0.99), size=(512, 1024), colour=(0.5, 0.4, 0.29), own=0.5, light=0.4, tile=True),
}


def fetch(scan):
    """The files of a scan: its .gltf, its .bin, its colours and its normals."""
    size, *digests = SCANS[scan]
    places = [f"gltf/{size}/{scan}/{scan}_{size}.gltf", f"gltf/8k/{scan}/{scan}.bin", f"jpg/{size}/{scan}/{scan}_diff_{size}.jpg", f"jpg/{size}/{scan}/{scan}_nor_gl_{size}.jpg"]
    names = [f"{scan}.gltf", f"{scan}.bin", f"{scan}_diff_{size}.jpg", f"{scan}_nor_gl_{size}.jpg"]
    return [grounds.download(URL + place, name, digest) for place, name, digest in zip(places, names, digests)]


def part(path, look):
    with Image.open(path) as picture:
        wide, high = picture.size
        box = [round(share * side) for share, side in zip(look["box"], (wide, high, wide, high))]
        return picture.convert("RGB").crop(box).resize(look["size"], Image.LANCZOS)


def repeating(values):
    """[values] so that they go on at their edges: each edge is blended with what lies half a tile on."""
    for axis in (0, 1):
        side = values.shape[axis]
        t = np.abs(np.arange(side) + 0.5 - side / 2) / (side / 2)
        keep = 1.0 - np.clip((t - 0.7) / 0.3, 0.0, 1.0) ** 2 * (3.0 - 2.0 * np.clip((t - 0.7) / 0.3, 0.0, 1.0))
        shape = [1, 1, 1]
        shape[axis] = side
        keep = keep.reshape(shape)
        values = values * keep + np.roll(values, side // 2, axis) * (1.0 - keep)
    return values


def make(name):
    look = LOOKS[name]
    _, _, colours, normals = fetch(look["scan"])
    picture = part(colours, look)
    # Calmed: what is finer than a few pixels is as strong as half of it.
    own, calm = (np.asarray(one, np.float64) / 255.0 for one in (picture, picture.filter(ImageFilter.MedianFilter(5))))
    own = 0.45 * own + 0.55 * calm
    light = own @ GREY
    seen = light > 0.02
    painted = light[..., None] * np.array(look["colour"]) / (np.array(look["colour"]) @ GREY)
    values = look["own"] * own + (1.0 - look["own"]) * painted
    values *= look["light"] / light[seen].mean()
    values = np.clip(values, 0.0, 1.0)
    normal = np.asarray(part(normals, look), np.float64) / 255.0
    if look.get("tile"):
        values, normal = repeating(values), repeating(normal)
    normal = normal * 2.0 - 1.0
    normal /= np.maximum(np.linalg.norm(normal, axis=-1, keepdims=True), 1e-6)
    for kind, some, quality, params in (("albedo", values, 86, {}), ("normal", normal * 0.5 + 0.5, 88, {"compress/normal_map": 1})):
        res = f"{OUT}{name}_{kind}.webp"
        Image.fromarray(np.rint(some * 255.0).astype(np.uint8)).save(asset_manifest.abs_path(res), quality=quality, method=6)
        write_import(res, params)


def write_import(res, params):
    """How Godot imports [res], if it has no .import file yet; it adds the rest itself."""
    params = {"compress/mode": 2, "mipmaps/generate": True, "detect_3d/compress_to": 0} | params
    path = asset_manifest.abs_path(res) + ".import"
    if not os.path.exists(path):
        with open(path, "w", encoding="utf-8") as f:
            f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n' + "".join(f"{key}={str(value).lower()}\n" for key, value in params.items()))


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the textures of the dead wood and the boulders from CC0 scans.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {name: [f"{OUT}{name}_{kind}.webp" for kind in ("albedo", "normal")] for name in LOOKS}
    os.makedirs(asset_manifest.abs_path(OUT), exist_ok=True)
    for name in manifest.select(PROG, owned, args):
        make(name)
        manifest.record(owned[name], asset_manifest.tool_path(__file__), {"source": "https://polyhaven.com/a/" + LOOKS[name]["scan"], "licence": "CC0"})
        print(f"{PROG}: made {name}", flush=True)


if __name__ == "__main__":
    main()

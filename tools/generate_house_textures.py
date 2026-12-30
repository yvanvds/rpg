#!/usr/bin/env python3
"""Makes the textures of the houses (#492; docs/design/houses.md, "What they are made of") in assets/houses/textures/ out of CC0 scans. The stone is that of
the rocks (assets/rocks/textures/).

    tools/generate_house_textures.py                # those that are missing or draft
    tools/generate_house_textures.py --only thatch  # one of them (repeatable)
    godot --headless --import

Each is a tile that repeats: <id>_albedo.webp, with how rough it is in alpha, and <id>_normal.webp. How wide it is in the world is in LOOKS here
and in the material that uses it (assets/houses/*.tres).

The scans (SCANS) are downloaded once, to the cache of tools/generate_grounds.py, and checked against their SHA-256. They are restyled as the ground
is, by the same steps: recognisable first, then its noise calmed, its shapes made clear and its colours moved to the game's.

It needs numpy and Pillow. Rules for --only, --all, --force and the manifest: tools/blender/asset_manifest.py.
"""

import argparse
import io
import os
import sys

import numpy as np
from PIL import Image

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "tools"))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import asset_manifest  # noqa: E402
import generate_fallen_scans as fallen  # noqa: E402
import generate_grounds as grounds  # noqa: E402

PROG = "generate_house_textures.py"
OUT = "res://assets/houses/textures/"
# Of each scan of Poly Haven (polyhaven.com/a/<name>), all CC0 as their pages say (read on 2026-12-30): how many metres it is wide, and the SHA-256 of
# its colours, normals, shade and height, as grounds.FILES has them.
SCANS = {
    "reed_roof_04": (2.5, ["1dca21bfddcce2c594619ffe1ce77c44530d43caebbb19a914db72a51f11a85e", "dfdeb50539e722fe1c870211cda02b94f142dc7d954cb158c0f831438ce6f507",
                           "7463f621909767e2769840a11ae5d9e5cf66fcb430a2fc18de4c6c56e22e8935", "e76579c065c517121e9904dced712c2affdc8a6c923fac382e5be179a62eb077"]),
    "clay_plaster": (2.0, ["e7ed1892b319d8a1ddb8b95242cc8b9d627bd2a558ec107da174a463f3dbc561", "126f8d299022ed26fa70e0fa213d2b34db58e1f9aced1ee571902b575dced754",
                           "bd9e6161c2ec8af153a9102587da07bd034d34a16ea30c105d809d1876f8e487", "638dbe2949aa0e7f9ccc240182c31724865a405eb78ec1fe8d3f5c702d355471"]),
    "rough_wood": (0.5, ["0bd2b3195db9b54d55aa0f842801220ec5e1d389f5fc1e670b378bdaca3f8e7b", "b75cb1e989407e442c3255f3e05ea8c40162c0e5dc2efc9ef2515fce61319194",
                         "bd7597ff0d2d6682e6990a0204b67260c001cdffe01acf95e8f8b43881edb4af", "11e031984e27ff58fa07b404e33ac9882b95f69b4686b7c8d352ff6f4bd4da2b"]),
    "weathered_brown_planks": (1.8, ["070ebc4c56a6729ca73a791f7cd3bab7670eb03bfa9ac0218864a554228bcc30", "1c4882afd62de8da66b6e0730894e1a08db1e0cdd2370bd8bce77a6935d8812b",
                                     "61fbdcbd05b7fd66f11f691833dbca6fe458038e97695cfd4b8a96c4e0425311", "d66f94edec9753b42f1dba40196dbc345707448423fa54976b6e9b7068062d56"]),
}
# What each knob does is at LOOKS of tools/generate_grounds.py. "box": the part of the scan that is used, from its left and top to its right and bottom,
# 0 to 1: that is then made to repeat again. "turned": by a quarter, so that boards lie along u.
LOOKS = {
    "thatch": dict(scan="reed_roof_04", box=(0, 0.1, 1, 1), colours=[(98, 76, 46), (164, 137, 90), (199, 173, 121), (234, 215, 168)],
                   own=0.12, fine=0.8, shapes=0.12, size=0.05, stains=0.3, normal=1.3, rough=(1.0, 0.9)),
    "limewash": dict(scan="clay_plaster", colours=[(206, 192, 164), (226, 215, 190), (234, 225, 204), (243, 237, 221)],
                     own=0.2, fine=0.6, shapes=0.10, size=0.12, stains=0.6, hollows=0.2, normal=1.5, rough=(0.98, 0.85)),
    "timber": dict(scan="rough_wood", colours=[(56, 41, 29), (108, 83, 60), (140, 111, 82), (178, 148, 113)],
                   own=0.25, fine=0.5, shapes=0.12, size=0.02, stains=0.12, normal=1.2, rough=(0.95, 0.75)),
    "boards": dict(scan="weathered_brown_planks", colours=[(84, 61, 42), (142, 110, 78), (168, 134, 97), (198, 165, 124)],
                   own=0.2, fine=0.35, shapes=0.12, size=0.03, stains=0.35, normal=1.0, rough=(0.95, 0.65)),
}


def files(name):
    return [f"{OUT}{name}_{kind}.webp" for kind in ("albedo", "normal")]


def fetch(look):
    """The pictures of the scan of a [look], by grounds.FILES, or of the part of it that is used."""
    scan = look["scan"]
    pictures = {kind: grounds.download(grounds.URL + name.format(scan), os.path.basename(name.format(scan)), digest)
                for (kind, name), digest in zip(grounds.FILES.items(), SCANS[scan][1])}
    if "box" not in look:
        return pictures
    for kind, path in pictures.items():
        with Image.open(path) as picture:
            box = [round(share * side) for share, side in zip(look["box"], picture.size * 2)]
            part = np.asarray(picture.convert("RGB").crop(box).resize((2 * grounds.SIDE,) * 2, Image.LANCZOS), np.float64)
        packed = io.BytesIO()
        Image.fromarray(np.rint(fallen.repeating(part)).astype(np.uint8)).save(packed, "PNG")
        packed.seek(0)
        pictures[kind] = packed
    return pictures


def make(name):
    look = LOOKS[name]
    colours, normals = grounds.restyled(look, fetch(look), SCANS[look["scan"]][0])
    colours[..., 3] = normals[..., 3]  # How rough it is takes the place of its height.
    for res, values, quality, params in zip(files(name), (colours, normals[..., :3]), (90, 88), ({}, {"compress/normal_map": 1})):
        Image.fromarray(np.rint(np.clip(values, 0.0, 1.0) * 255.0).astype(np.uint8)).save(asset_manifest.abs_path(res), quality=quality, method=6)
        fallen.write_import(res, params)


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the textures of the houses from CC0 scans.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {name: files(name) for name in LOOKS}
    os.makedirs(asset_manifest.abs_path(OUT), exist_ok=True)
    for name in manifest.select(PROG, owned, args):
        make(name)
        manifest.record(owned[name], asset_manifest.tool_path(__file__), {"source": "https://polyhaven.com/a/" + LOOKS[name]["scan"], "licence": "CC0"})
        print(f"{PROG}: made {name}", flush=True)


if __name__ == "__main__":
    main()

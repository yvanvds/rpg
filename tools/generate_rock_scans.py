#!/usr/bin/env python3
"""Makes the textures of the rocks (#417; docs/design/trees-and-foliage.md, "Rocks"), in assets/rocks/textures/ out of CC0 scans, and
fetches the scanned stones that tools/generate_rocks.gd makes rocks from.

    tools/generate_rock_scans.py                 # those that are missing or draft
    tools/generate_rock_scans.py --only granite  # one of them (repeatable)
    godot --headless --import

Each is <id>_albedo.webp and <id>_normal.webp: a tile for each family of rock (TILES), for the shapes that tools/generate_rock_shapes.py makes, and
the skin of each scanned stone (STONES). Each goes towards the colours of its family (FAMILIES), so that what lies together is of one rock,
and what is finer than a hand is calmed.

The scans (SCANS) are downloaded once, to the cache of tools/generate_grounds.py, and checked against their SHA-256.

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
import generate_fallen_scans as fallen  # noqa: E402
import generate_grounds as grounds  # noqa: E402

PROG = "generate_rock_scans.py"
OUT = "res://assets/rocks/textures/"
URL = "https://dl.polyhaven.org/file/ph-assets/"
SIDE = 1024

# Of each scan of Poly Haven (polyhaven.com/a/<name>) the SHA-256 of its files: of a model its .gltf, its .bin, its colours and its normals; of a
# texture its colours and its normals. All are CC0, as their pages say (read on 2026-12-28).
SCANS = {
    "namaqualand_boulder_02": ("e181b722c8c8bd56f98ab8883b283b3cb3c437c372af3b831aec2f94c22fe0f2", "0f6daa7ec9b1a92207c0b09b737ff1eec904aebc1c1eada778afa6e5eacd55c0",
        "0f81c51224deb025079f10dad21530e77e42baad541eb766922fe8fc6e46a88e", "3067767374241dec6612ad60cc806cb9e30594f784d74f19a7cda4cdc2d28cc0"),
    "namaqualand_boulder_03": ("5d135c8e3a74edf7f53ae04d41deed19582ed6ced6d629d5d51e730319ed0dcb", "d24151021ed310fe3207f1b5964bff22b583e77d2617427a88b5dcbc0447a475",
        "d7bfae01eed80a6318679f13a8be14253fa0f6338b93f6e2126946f86bea4f82", "e83ccfe677a6c82aadd56d1e5138aa97823a23cde32573dd65dafb321fffeb33"),
    "namaqualand_boulder_04": ("199a6ff206a09086a82542238dbdc0e024832d8662c3f5648dd4b6bbf3e3c724", "99ba28ddc8da9ba24e1a419e69ed05f14c4b483bf06268a8a77495545985318a",
        "26f69446ee57722c402b45d22240a08ffc6b272fe3d3a42aaa733093f3eb6f50", "3621233d2c493167b7897fb339ca935d50a1c2f8b9f700a8c8a7b0cc765ae464"),
    "namaqualand_boulder_05": ("d2e1f687c01176703e76b6c6d9ff7a98c868a3c6402c7d97bc17a613e9c64fcc", "a60ade71de8612c873f9112159ed5d93dcba58979007a0915bc10d551a9ed03c",
        "2645ed1fb098c26edd1e578cf21168f35ae99dfb91125cc0984bb48290741cd1", "c06189c42343caf3985cda8e123423414e6f7f777c46363c6a39e8164158cf2e"),
    "namaqualand_boulder_06": ("405f95c207f1b48b1d3f84a04e9458e62f4d4269ff62f32b1ee870a8b4471dea", "c74e1f84fd9b48ba86420263804da0899d4d2d2f470276be801ef450ac5e08f3",
        "f0420241be612a043e2afbecf46e2681743ee6bba58a85d5a32a424a3a849aaa", "d4a8317d2a081439121f7f1ad37af55714826e70d55a7dc51b4b5444c362a663"),
    "namaqualand_boulders_01": ("d419fb3aaf5477c475eff7f25c40114d003222d465f30eafebefd3af4dd66168", "0c37e75570ec72a1e8b76fdfc1fa7d5ae62cc4ff1363f244fe06892d12618b78",
        "50b0df89cd96e47f22c7723ef822f712c2cb3071ec114bd4fb7981c0be0b74be", "5e242a15447bb350ef1bb6ca7f62270078ba8ef3ad1b440432c9013dbc5a520d"),
    "boulder_01": ("52d118b56748a18509e4ec0075d07b254d72a0401793f22363c0bb3a682e7361", "7f5b06503d62bd95bfe9c6b8a354a5cc8ff04a4d271a8cf87a3e3125db4232d7",
        "90bbaa17c1fe0254d2b0b6e5148264fa834953a72724d566f14af029eebe3ca3", "5174b318712ac7725cbcb55d422607f9c66d7f8d035c5412ab897b5939e2db6b"),
    "rock_07": ("b0ff2386f1225784707df0a07b8bfb0e35e220a42b89a2be5e9e6ac035aa2a85", "e4a532a6d6cf4a08c288f501b790f32cba0528136a29959ce774c3cd39369e7e",
        "f83d8439faccbda1c74a37421ef9bada9719eff790db000d87ba34c21bce6f72", "9d5c4dc97891ceb04861ae1194caad64b99b0b486e59572d84537e4e0df4183f"),
    "rock_09": ("f5f430215ad93e3d95755aa78c1c84a619497dfdc1ee297f8ac35df607ee03a3", "780c37d6fc11ca3a01c3763535ef883908b6007271a46bd446d2289ded820751",
        "657406a77530db692061b475681f98cbf1c67be81a5c422830dbe6eb36df813a", "944b7763b6431671e07b4e7ebe082cf747e791513e27c830a3bb2dbee0246614"),
    "coast_rocks_05": ("731e3c8651c6afd097b91e9d0100ef23e874f34f1f2bc0a741f3c07b0f38eb29", "c46b19d62dd5d42d5f03bc7508e22fdc00ec88fa197b4fdf8db8e40929ea13cc",
        "3e95fdf0955df96007bddec6053ddb8809575426337ca3a10901649037f9e7c7", "2392a5d3ace4365cb6b7d5fd533c5c214a5e5c0a6e4dbfc84565737888f2c5f0"),
    "marble_cliff_05": ("3b3cc8260290b381a0625047d8c6220f2a4ce7b1d1c7613c41cf2180288e7518", "98ba11141e4d6e7e12430ac1c88f388935736b68e35b7db63db9d377e9b035a3"),
    "lichen_rock": ("f2ec7a10c6cb929653278e00dcfb0e7e07aea178136a37eac7478d2b9cdd5e96", "89b28336282a07492080a20725d18c7649ae69b1d8e10187ffe143c804bd6d2c"),
    "cliff_side": ("bc6f92d72eb6383ecc3a1094ed9f5b37efb36ccf83cf29699bb5990e6775afee", "eec5c0bb3daa1ad72f0f9c1d19caf78e84dfedcf3283b35b5a5dcf163718025f"),
    "sandstone_cracks": ("6d3f99604c85a818277150db784ac66e67a4d91ddc255dabf61b3e956564090d", "904e852268e1fb1bd5c0d035382f6a0e64c98dceea784fe957b1983d98b0231a"),
    "dark_rock": ("0f01bfec36ec4546e23576a10c52ef073f9eb815826c5fce2a1cdb08cd8188b8", "abb3c5f1f932693537333a6d467c3e79bb810afa84416d0deaa10ead9fb4f628"),
}

# The colour of each family's rock, how much a scan keeps of its own, how light it is, and how much stronger or weaker its lights and darks are.
FAMILIES = {
    "granite": dict(colour=(0.475, 0.48, 0.485), own=0.3, light=0.43, strength=0.95),
    "slate": dict(colour=(0.28, 0.3, 0.33), own=0.2, light=0.27, strength=0.5),
    "iron": dict(colour=(0.44, 0.285, 0.205), own=0.3, light=0.3, strength=0.95),
    "sand": dict(colour=(0.76, 0.52, 0.32), own=0.3, light=0.52, strength=0.75),
    "coast": dict(colour=(0.3, 0.29, 0.275), own=0.3, light=0.27, strength=0.9),
}
# Of each family the scan of which its tile is made; "part": the share of its picture, for one that covers much more than the others.
TILES = {
    "granite": dict(scan="marble_cliff_05", part=0.25),
    "slate": dict(scan="lichen_rock"),
    "iron": dict(scan="cliff_side"),
    "sand": dict(scan="sandstone_cracks"),
    "coast": dict(scan="dark_rock"),
}
# The skin of a scanned stone -> its scan and its family.
STONES = {
    "granite_a": ("namaqualand_boulder_03", "granite"),
    "granite_b": ("namaqualand_boulder_04", "granite"),
    "granite_c": ("namaqualand_boulder_02", "granite"),
    "granite_d": ("namaqualand_boulders_01", "granite"),
    "iron_a": ("boulder_01", "iron"),
    "iron_b": ("namaqualand_boulder_06", "iron"),
    "iron_c": ("rock_07", "iron"),
    "iron_d": ("rock_09", "iron"),
    "sand_a": ("namaqualand_boulder_05", "sand"),
    "coast_a": ("coast_rocks_05", "coast"),
}


def fetch(scan):
    """The files of a scan, in the order of its digests; the last two are its colours and its normals."""
    is_model = len(SCANS[scan]) == 4
    pictures = f"{'Models' if is_model else 'Textures'}/jpg/2k/{scan}/{scan}"
    places = [f"{pictures}_diff_2k.jpg", f"{pictures}_nor_gl_2k.jpg"]
    if is_model:
        places = [f"Models/gltf/2k/{scan}/{scan}_2k.gltf", f"Models/gltf/8k/{scan}/{scan}.bin", *places]
    names = [os.path.basename(place).replace("_2k.gltf", ".gltf") for place in places]
    return [grounds.download(URL + place, name, digest) for place, name, digest in zip(places, names, SCANS[scan])]


def make(name):
    is_tile = name in TILES
    scan, family = (TILES[name]["scan"], name) if is_tile else STONES[name]
    look = FAMILIES[family]
    colours, normals = fetch(scan)[-2:]
    pictures = []
    for path in (colours, normals):
        with Image.open(path) as picture:
            picture = picture.convert("RGB")
            if is_tile and "part" in TILES[name]:
                some = round(picture.width * TILES[name]["part"] ** 0.5)
                picture = picture.crop((0, 0, some, some))
            pictures.append(picture.resize((SIDE, SIDE), Image.LANCZOS))
    # Calmed: what is finer than a few pixels is as strong as half of it.
    own, calm = (np.asarray(one, np.float64) / 255.0 for one in (pictures[0], pictures[0].filter(ImageFilter.MedianFilter(5))))
    own = 0.5 * own + 0.5 * calm
    normal = np.asarray(pictures[1], np.float64) / 255.0
    if is_tile:
        # No large part of it is lighter than the rest, or one would see the tiles from afar.
        broad = np.asarray(Image.fromarray(np.uint8(own @ fallen.GREY * 255.0)).convert("L").resize((8, 8), Image.BOX).resize((SIDE, SIDE), Image.BICUBIC), np.float64) / 255.0
        own = own * (broad.mean() / np.maximum(broad, 0.05))[..., None] ** 0.8
        own, normal = fallen.repeating(own), fallen.repeating(normal)
    light = own @ fallen.GREY
    seen = light > 0.02
    light = light[seen].mean() * (np.maximum(light, 1e-3) / light[seen].mean()) ** look["strength"]
    colour = np.array(look["colour"])
    painted = light[..., None] * colour / (colour @ fallen.GREY)
    # Its own colours, about the mean of them.
    tinted = own * (own[seen].mean(0) @ fallen.GREY / np.maximum(own[seen].mean(0), 1e-3)) * colour / (colour @ fallen.GREY)
    values = look["own"] * tinted + (1.0 - look["own"]) * painted
    values = np.clip(values * look["light"] / (values @ fallen.GREY)[seen].mean(), 0.0, 1.0)
    normal = normal * 2.0 - 1.0
    normal /= np.maximum(np.linalg.norm(normal, axis=-1, keepdims=True), 1e-6)
    for res, some, quality, params in zip(files(name), (values, normal * 0.5 + 0.5), (86, 88), ({}, {"compress/normal_map": 1})):
        Image.fromarray(np.rint(some * 255.0).astype(np.uint8)).save(asset_manifest.abs_path(res), quality=quality, method=6)
        write_import(res, {"compress/mode": 2, "mipmaps/generate": True, "detect_3d/compress_to": 0} | params)
    return scan


def write_import(res, params):
    """How Godot imports [res], if it has no .import file yet; it adds the rest itself."""
    path = asset_manifest.abs_path(res) + ".import"
    if not os.path.exists(path):
        with open(path, "w", encoding="utf-8") as f:
            f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n' + "".join(f"{key}={str(value).lower()}\n" for key, value in params.items()))


def files(name):
    return [f"{OUT}{name}_{kind}.webp" for kind in ("albedo", "normal")]


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the textures of the rocks from CC0 scans.")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {name: files(name) for name in [*TILES, *STONES]}
    os.makedirs(asset_manifest.abs_path(OUT), exist_ok=True)
    for name in manifest.select(PROG, owned, args):
        scan = make(name)
        manifest.record(owned[name], asset_manifest.tool_path(__file__), {"source": "https://polyhaven.com/a/" + scan, "licence": "CC0"})
        print(f"{PROG}: made {name}", flush=True)


if __name__ == "__main__":
    main()

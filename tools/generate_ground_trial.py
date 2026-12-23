#!/usr/bin/env python3
"""Makes the textures of the ground trial (#277; docs/design/world-building.md,
"The trial of three grounds") in assets/ground/trial/ out of CC0 scans: beach sand,
grassland soil and mountain rock, three textures for each.

    tools/generate_ground_trial.py                      # those that are missing or draft
    tools/generate_ground_trial.py --only rock_face     # one of them (repeatable)
    tools/generate_ground_trial.py --sheet FILE         # and a sheet: scan and texture
    godot --headless --import

It downloads the scans (SCANS, 150 MB) once, to ~/.cache/rpg-worldgen/scans/, and
checks each file against its SHA-256. Each texture is two tiles of SIDE x SIDE pixels,
as Terrain3D wants them: <name>_albedo.webp, with the height in alpha, and
<name>_normal.webp (green is up), with the roughness in alpha. trial_textures.tres
lists them behind the eight old ones, by whose numbers the ground is painted, each
repeated at the real width of its scan. variation.webp holds four fields of smooth noise.

Stylised, but not painted: what is only a slow stain over the tile is taken out, for it
would show the tiles; the fine noise is calmed down with a filter that keeps edges; the
shapes are made clear from the scan's heights; and the colours move most of the way to
the game's palette. The knobs are in LOOKS.

It needs numpy and Pillow. Rules for --only, --all, --force and the manifest:
tools/blender/asset_manifest.py.
"""

import argparse
import hashlib
import multiprocessing
import os
import sys
import urllib.request

import numpy as np
from PIL import Image

REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.join(REPO, "tools", "blender"))

import asset_manifest  # noqa: E402

PROG = "generate_ground_trial.py"
OUT = "res://assets/ground/trial/"
LIST, NOISE = "trial_textures", "variation"
CACHE = os.path.join(os.path.expanduser("~"), ".cache", "rpg-worldgen", "scans")
SIDE = 1024
QUALITY = 92
AGENT = "ground-texture-fetch/1.0"

# Scans of Poly Haven, all CC0, as each one's page says (polyhaven.com/a/<scan>, read
# on 2026-12-23). The width is the real one, in metres, that Poly Haven gives.
SCANS = {
    "sand_03": (2, "Charlotte Baglioni", [
        "538453033d28a64c671b89389a6ee904184af18d365adb5a15d5ea9e1eb5705b",
        "ce870ef363010e0b96faa47f3fac47982cdbb40e3a59c0fe23fa64f587f54c7f",
        "ceb075a91634f980a3956ebe4edfc3d748e3211ed19bf843612021662b32ee2f",
        "1e706101f1e9e527ec2001a1236ffd64483829c4a99b6b0852ba01ddce1f8a85",
    ]),
    "aerial_beach_01": (30, "Rob Tuytel", [
        "1803d7e2861b304bea6d2e124dcd4c657fcb93843b84c17bb2db98ce48a87e4e",
        "0f35185b7225fe2027897bb7e4586c7deb048817524f1ed104fdae7ce80bdc06",
        "1dc21f260246d0e651836d3d473e166a61370d0784bcf91e2da3e7ab7c025f9d",
        "0e4d9e1ffeba996231abffb5fbea39d5688593e0180d5cde8f91dc6e63e3e79f",
    ]),
    "coast_sand_03": (3, "Rob Tuytel", [
        "b64e5eb08f7d83d05ef2f277e67c78e4619bd1b87a34638458f03868def2fb89",
        "4f3c0865e73288670522f5c426d18e21f53bf122e88b2b61e442af94cf8cb623",
        "10870cd287cdcb13fcc3fbc4060f3fac6b3daf3223c9a2f90ec2626e1043eced",
        "b50f68d487b185030d7a2bd018308ff2555fd5cd817d48217f6449a43500eaed",
    ]),
    "brown_mud_dry": (1.3, "Rob Tuytel", [
        "5f567f61a7e139101441a1209e9c174a4f92dce489b28bb168f6bfd0ca07e411",
        "b2cc46b8497f1c4a1e9cd51883175b1ae1c4eb8862c553573efb41ca0a4088bc",
        "ad7a0128cb0adb06116802b502f9bb47f6e231efb571cbc9331db76327eabac3",
        "c882cc0da52d76a968158fff376d6685eeeaf1afe38d14a1f3949adb6d01fa56",
    ]),
    "forest_ground_05": (2, "Charlotte Baglioni", [
        "5a626d6512200a868a0c03bad046076ff07c60ab8ead6f4af9d5fa82c1bc09c6",
        "55f8c6675c20c69da33c6daa2052580746996441feae3de53c9b720b3b4fcc49",
        "698bab58ef770fa57fb96ea7256c878973532bb099492ddec5b8bbdeebe4ec1a",
        "0e9bb68ff5d12d6cbed876bcf2fb1c531e43d248e1fbee7d0d266cb3d49b4f8b",
    ]),
    "grass_ground": (2.51, "Charlotte Baglioni", [
        "4272bddc71a7fa659d1deeb13a9df8c42e68a5ac8cde7523187e4a081e028258",
        "effa95c06af273c974476d9a74a234668a1c9292f60fffb4fa40348d638ee7f3",
        "79554d3cb2c1cbf4351960e16bc6bba004fa3112d256ff1b500ac994694b5673",
        "536f0c619ba74e3b29c9d38b7e9dcdcc2d8f597acb6cf297a6c752ec9e90e082",
    ]),
    "rock_face_03": (2.7, "Dario Barresi, Rico Cilliers", [
        "644ee79df7ffbf5f6afc330b64dd3f33794bab8820915fe61ffe0c88ecfd7ece",
        "a498cef4ba6191f6959b6d03fb835263c77271948264a289af24497ab7111dec",
        "1921303981d12bccf72dd29d8a8daf823f1d9bb60400b447c64757203c1e2dad",
        "3cb398fc7e958c4a1c05428dbdb124da70ac5c62dab0820c1fada48065370d2b",
    ]),
    "marble_cliff_05": (20, "Amal Kumar", [
        "3b3cc8260290b381a0625047d8c6220f2a4ce7b1d1c7613c41cf2180288e7518",
        "98ba11141e4d6e7e12430ac1c88f388935736b68e35b7db63db9d377e9b035a3",
        "fce24f3c8de2096d58da03f2e1cd22cfe65af97de81247c23db03e7334cda7b0",
        "56ba432965085f36625bb43a29a2d53863c173e2e60d93eee17fc7331121f295",
    ]),
    "gray_rocks": (1.8, "Dimitrios Savva", [
        "01de284f33b6c075386aea11f053df4f64cd4a42cb39e6d14d6adcc22d021ffa",
        "750c5a74138c33314643e32ade98f429b10ee323eef89091b7796e1aed70a3bd",
        "d272d949e55e720c4b91bff46eed8553af1e2402128a121899a758e2116aa1bf",
        "ddb30285cf411f4840d46d5c0040e23085bded545108c1d80101343be3c69def",
    ]),
}
FILES = {"diff": "jpg/2k/{0}/{0}_diff_2k.jpg", "normal": "jpg/2k/{0}/{0}_nor_gl_2k.jpg",
         "arm": "jpg/2k/{0}/{0}_arm_2k.jpg", "height": "png/2k/{0}/{0}_disp_2k.png"}
URL = "https://dl.polyhaven.org/file/ph-assets/Textures/"

# In the order of scenes/world/ground_trial.gdshader. For each texture: its scan; the
# colours of its darkest to its lightest places; how much of the scan's own colour is
# kept beside them; how much of its fine noise; how strongly shapes are brought out; the
# size of those shapes in metres; above which size (metres) stains are taken out, by
# default a ninth of the tile; how dark its hollows are, by default 0.45; how strong the
# normals are; and its roughness, from hollow to height.
LOOKS = {
    "sand_firm": dict(scan="sand_03", colours=[(180, 150, 108), (196, 167, 123), (205, 177, 133), (214, 189, 147)],
                      own=0.1, fine=0.5, shapes=0.04, size=0.12, hollows=0.15, normal=1.3, rough=(0.95, 0.88)),
    "sand_ripples": dict(scan="aerial_beach_01", colours=[(148, 119, 84), (184, 154, 112), (207, 179, 136), (228, 206, 166)],
                         own=0.1, fine=0.6, shapes=0.10, size=0.5, normal=1.0, rough=(0.95, 0.88)),
    "sand_shells": dict(scan="coast_sand_03", colours=[(166, 137, 98), (206, 177, 134), (228, 205, 166), (244, 232, 208)],
                        own=0.12, fine=0.4, shapes=0.10, size=0.03, normal=0.9, rough=(0.95, 0.7)),
    "soil_crumbs": dict(scan="brown_mud_dry", colours=[(63, 54, 41), (101, 88, 66), (133, 116, 89), (167, 149, 119)],
                        own=0.3, fine=0.35, shapes=0.10, size=0.03, stains=0.1, normal=0.9, rough=(1.0, 0.85)),
    "soil_firm": dict(scan="forest_ground_05", colours=[(78, 67, 50), (107, 92, 69), (128, 112, 86), (158, 141, 111)],
                      own=0.3, fine=0.5, shapes=0.08, size=0.06, normal=1.0, rough=(0.98, 0.85)),
    "soil_turf": dict(scan="grass_ground", colours=[(72, 74, 49), (98, 99, 65), (119, 118, 80), (147, 142, 102)],
                      own=0.3, fine=0.45, shapes=0.10, size=0.06, stains=0.1, normal=0.9, rough=(1.0, 0.9)),
    "rock_face": dict(scan="rock_face_03", colours=[(68, 65, 61), (111, 107, 100), (141, 135, 126), (175, 167, 154)],
                      own=0.2, fine=0.6, shapes=0.14, size=0.12, normal=1.0, rough=(0.95, 0.75)),
    "rock_cliff": dict(scan="marble_cliff_05", colours=[(68, 65, 61), (111, 107, 100), (141, 135, 126), (175, 167, 154)],
                       own=0.2, fine=0.5, shapes=0.14, size=0.7, normal=1.0, rough=(0.95, 0.75)),
    "rock_scree": dict(scan="gray_rocks", colours=[(62, 59, 54), (112, 107, 99), (142, 136, 125), (174, 166, 152)],
                       own=0.12, fine=0.3, shapes=0.10, size=0.05, normal=1.0, rough=(0.95, 0.75)),
}
# Terrain3D's list starts with the old textures, with their numbers; those of the trial
# are numbered on from there, in the order of LOOKS.
OLD = "res://assets/ground/ground_textures.tres"
FIRST = 8


# -- Scans ---------------------------------------------------------------------

def fetch(scan):
    """The paths of the files of [scan], downloaded if they are not there yet."""
    found = {}
    os.makedirs(CACHE, exist_ok=True)
    for kind, digest in zip(FILES, SCANS[scan][2]):
        url = URL + FILES[kind].format(scan)
        path = found[kind] = os.path.join(CACHE, os.path.basename(url))
        if not os.path.exists(path):
            print(f"{PROG}: downloading {url}", flush=True)
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": AGENT}), timeout=120) as answer:
                data = answer.read()
            with open(path + ".part", "wb") as f:
                f.write(data)
            os.replace(path + ".part", path)
        with open(path, "rb") as f:
            got = hashlib.sha256(f.read()).hexdigest()
        if got != digest:
            sys.exit(f"{PROG}: {path} is not the file that was checked: its SHA-256 is {got}, not {digest}")
    return found


def read(path):
    """A picture as numbers from 0 to 1, SIDE x SIDE, with its channels last."""
    with Image.open(path) as picture:
        values = np.asarray(picture)
    values = values.astype(np.float32) / (65535.0 if values.dtype != np.uint8 else 255.0)
    if values.ndim == 2:
        values = values[..., None]
    every = values.shape[0] // SIDE
    return values.reshape(SIDE, every, SIDE, every, -1).mean(axis=(1, 3))


# -- Stylising -----------------------------------------------------------------

def blurred(values, sigma):
    """Over the edges of the tile too, as it repeats. [sigma] in pixels."""
    fz, fx = np.meshgrid(np.fft.fftfreq(SIDE), np.fft.rfftfreq(SIDE), indexing="ij")
    keep = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx ** 2 + fz ** 2))
    if values.ndim == 3:
        return np.stack([blurred(values[..., i], sigma) for i in range(values.shape[-1])], axis=-1)
    return np.fft.irfft2(np.fft.rfft2(values) * keep, (SIDE, SIDE)).astype(np.float32)


def calmed(values, sigma, edge):
    """Smooth where [values] differ by less than about [edge], sharp where they differ
    by more: a guided filter of the picture by itself."""
    mean = blurred(values, sigma)
    spread = np.maximum(blurred(values * values, sigma) - mean * mean, 0.0)
    keep = spread / (spread + edge * edge)
    return blurred(keep, sigma) * values + blurred(mean * (1.0 - keep), sigma)


def spread_out(values, low=1.0, high=99.0):
    """[values] from 0 to 1, but for the few that lie outside those percentages."""
    a, b = np.percentile(values, [low, high])
    return np.clip((values - a) / max(b - a, 1e-6), 0.0, 1.0)


def without_stains(values, sigma):
    """Without what changes slowly over the tile, which would show as a pattern from
    afar. The shader mixes the ground at those sizes itself."""
    return values - blurred(values, sigma) + values.mean(axis=(0, 1))


def ramp(colours, t):
    at = np.linspace(0.0, 1.0, len(colours))
    return np.stack([np.interp(t, at, [colour[i] / 255.0 for colour in colours]) for i in range(3)], axis=-1)


def stylise(name):
    """(the colour with the height, the normal with the roughness) of a texture."""
    look = LOOKS[name]
    paths = fetch(look["scan"])
    metre = SIDE / SCANS[look["scan"]][0]
    shape = max(look["size"] * metre, 2.0)
    stain = look.get("stains", SCANS[look["scan"]][0] / 9.0) * metre

    height = without_stains(read(paths["height"])[..., 0], stain)
    height = spread_out(calmed(height, 3.0, 0.25 * height.std()))
    # Where the ground stands out of what is round it, and where it lies lower.
    form = height - blurred(height, shape)
    form = np.tanh(form / (1.5 * form.std() + 1e-6))

    colour = without_stains(read(paths["diff"])[..., :3], stain)
    light = colour.mean(axis=-1)
    calm = calmed(calmed(light, 2.0, 0.05), 5.0, 0.05)
    light = spread_out(calm + look["fine"] * (light - calm), 0.5, 99.5)
    # As much light as shade, whatever the scan had, and then the shapes over it.
    light = np.clip(light - np.median(light) + 0.5 + look["shapes"] * form, 0.0, 1.0)
    painted = ramp(look["colours"], light)
    tint = blurred(colour - colour.mean(axis=-1, keepdims=True), 3.0)
    tint -= tint.mean(axis=(0, 1))
    painted += look["own"] * 1.6 * tint
    arm = read(paths["arm"])
    painted *= 1.0 - look.get("hollows", 0.45) * (1.0 - arm[..., :1])

    normal = read(paths["normal"])[..., :3] * 2.0 - 1.0
    flat = normal[..., :2] - blurred(normal[..., :2], SIDE / 6.0)
    flat = look["normal"] * (look["fine"] * flat + (1.0 - look["fine"]) * blurred(flat, 1.8))
    normal = np.dstack([flat, np.full(flat.shape[:2], 1.0)])
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    low, high = look["rough"]
    rough = low + (high - low) * np.clip(0.5 + 0.5 * form, 0.0, 1.0)
    return np.dstack([painted, height]), np.dstack([normal * 0.5 + 0.5, rough])


def variation():
    """Four fields of smooth noise that repeat, each from 0 to 1 with a half in the
    middle: large shapes with smaller ones on them."""
    rng = np.random.default_rng(277)
    fz, fx = np.meshgrid(np.fft.fftfreq(SIDE) * SIDE, np.fft.rfftfreq(SIDE) * SIDE, indexing="ij")
    f = np.hypot(fx, fz)
    keep = np.where((f >= 3.0) & (f <= 260.0), np.maximum(f, 1.0) ** -1.75, 0.0)
    fields = []
    for _ in range(4):
        field = np.fft.irfft2(np.fft.rfft2(rng.standard_normal((SIDE, SIDE))) * keep, (SIDE, SIDE))
        fields.append(np.clip(0.5 + field / (5.0 * field.std()), 0.0, 1.0))
    return np.dstack(fields)


# -- Files ---------------------------------------------------------------------

def files(name):
    if name == LIST:
        return [OUT + LIST + ".tres"]
    if name == NOISE:
        return [OUT + NOISE + ".webp"]
    return [f"{OUT}{name}_{kind}.webp" for kind in ("albedo", "normal")]


def save(values, res, **options):
    picture = Image.fromarray(np.rint(np.clip(values, 0.0, 1.0) * 255.0).astype(np.uint8), "RGBA")
    # "exact" keeps the colour where the alpha is 0: it is not transparency here.
    picture.save(asset_manifest.abs_path(res), exact=True, method=6, **options)


def list_text():
    """trial_textures.tres: the eight old textures, then the trial's."""
    with open(asset_manifest.abs_path(OLD), encoding="utf-8") as f:
        old = f.read()
    head, rest = old.split("[sub_resource", 1)
    subs, resource = ("[sub_resource" + rest).split("[resource]")
    sources, assets = "", ""
    for i, (name, look) in enumerate(LOOKS.items()):
        for kind in ("albedo", "normal"):
            sources += f'[ext_resource type="Texture2D" path="{OUT}{name}_{kind}.webp" id="{name}_{kind}"]\n'
        assets += (f'[sub_resource type="Terrain3DTextureAsset" id="{name}"]\nname = "{name}"\nid = {FIRST + i}\n'
                   f'albedo_texture = ExtResource("{name}_albedo")\nnormal_texture = ExtResource("{name}_normal")\n'
                   f"uv_scale = {1.0 / SCANS[look['scan']][0]:.6g}\n\n")
    listed = "".join(f', SubResource("{name}")' for name in LOOKS)
    end = resource.rstrip().rindex("]")
    return head.rstrip() + "\n" + sources + "\n" + subs + assets + "[resource]" + resource[:end] + listed + resource[end:]


def make(name):
    """Writes the files of a texture, and gives what the manifest says of its source."""
    out = files(name)
    if name == NOISE:
        save(variation(), out[0], quality=100, lossless=True)
        return {}
    if name == LIST:
        with open(asset_manifest.abs_path(out[0]), "w", encoding="utf-8") as f:
            f.write(list_text())
        return {}
    for values, path in zip(stylise(name), out):
        save(values, path, quality=QUALITY)
    scan = LOOKS[name]["scan"]
    return {"source": f"https://polyhaven.com/a/{scan}", "licence": "CC0", "width_m": SCANS[scan][0]}


def sheet(path):
    """The scans as they are, over the textures made of them, a metre and a half wide."""
    side, rows = 384, []
    for row in range(2):
        tiles = []
        for name, look in LOOKS.items():
            source = fetch(look["scan"])["diff"] if row == 0 else asset_manifest.abs_path(files(name)[0])
            with Image.open(source) as picture:
                wide = round(picture.width * min(1.5 / SCANS[look["scan"]][0], 1.0))
                tiles.append(np.asarray(picture.convert("RGB").crop((0, 0, wide, wide)).resize((side, side), Image.LANCZOS)))
        rows.append(np.hstack(tiles))
    Image.fromarray(np.vstack(rows)).save(path)


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Makes the textures of the ground trial from CC0 scans.")
    asset_manifest.add_arguments(parser)
    parser.add_argument("--sheet", metavar="FILE", help="also write a picture of the scans and the textures beside each other")
    args = parser.parse_args()
    manifest = asset_manifest.Manifest()
    owned = {name: files(name) for name in [*LOOKS, NOISE, LIST]}
    build = manifest.select(PROG, owned, args)
    os.makedirs(asset_manifest.abs_path(OUT), exist_ok=True)
    with multiprocessing.Pool(min(len(LOOKS), os.cpu_count() // 2)) as pool:
        made = dict(zip(build, pool.map(make, build)))
    for name in build:
        print(f"{PROG}: made {name}", flush=True)
        manifest.record(owned[name], asset_manifest.tool_path(__file__), made[name])
    if args.sheet:
        sheet(args.sheet)


if __name__ == "__main__":
    main()

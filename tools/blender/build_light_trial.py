"""Builds the assets of the trial of a smoother light (#284;
docs/design/art-direction.md, "The trial of a smoother light"): skin textures for the
base body, and the iron-bound chest and the brass lantern again from their raw scans, with
more triangles and finer normal maps. The approved assets stay as they are: these go beside
them, in assets/light_trial/.

    tools/blender/run.sh tools/blender/build_light_trial.py [--only ID]... [--all] [--force] [--in DIR] [--out DIR]

- **skin**: the same two MPFB skins as the approved texture (tools/blender/build_base_body.py),
  averaged, and then only calmed: a filter that keeps edges takes away pores and freckles.
  There is no paint filter over it and there are no colour bands. Its mean colour is the approved
  one's, so every skin tint gives the same skin. Beside it, a normal map (lips, lids, knuckles
  and creases, from the light and dark of the skins) and a roughness map (the lips shine more,
  the scalp not at all).
- **chest_ironbound_1**, **lantern_brass_1**: turned and scaled as
  tools/blender/cleanup_generated.py did, so they stand where the approved ones do. From a finer
  shell, with a normal map of the raw model itself, and with one texture for the light: R the
  painted occlusion, G the roughness, B the metal, all three from the raw model.

--in is where the raw models are (by default test3d_01/models in $RPG_ASSET_DATA, else in
asset_runs/); it only reads there. Needs no GPU.
"""

import argparse
import os
import sys

import bpy
import numpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_manifest  # noqa: E402
import build_base_body as body  # noqa: E402
import cleanup_generated as cleanup  # noqa: E402

PROG = "build_light_trial.py"
REPO = body.REPO
DEFAULT_OUT = os.path.join(REPO, "assets", "light_trial")
BATCH = os.path.join(REPO, "asset_batches", "test3d_01.json")
SKIN = "skin"

# The props. The shell is a voxel remesh this many voxels across (the approved ones' 256),
# simplified to this many triangles; the engine makes the levels of detail at import. The scan
# takes some places of the chest's wood for metal: with "brown_is_wood", what is brown is none
# (its green under BROWN of its red).
PROPS = {
    "chest_ironbound_1": {"asset": "chest_ironbound", "triangles": 16000, "brown_is_wood": True},
    "lantern_brass_1": {"asset": "lantern_brass", "triangles": 24000},
}
BROWN = (0.62, 0.78)
SHELL_VOXELS = 512
TEXTURE_SIZE = 2048
WEBP_QUALITY = 92

# This many pixels along the edge of the skin's islands are painted anew from what is inside.
SEAM = 3
# The skin. The calming is a guided filter: within CALM_RADIUS pixels, variation of the
# brightness under CALM_LEAST (a standard deviation) goes, and stronger edges stay.
CALM_RADIUS = 7
CALM_LEAST = 0.035
SKIN_SATURATION = 1.3
# The normal map's height is the brightness between these two sizes of detail, in pixels.
DETAIL_SIZES = (1.6, 14.0)
DETAIL_MOST = 0.05
DETAIL_DEPTH = 22.0
# The lips, in the texture: (left, top, right, bottom) as shares, and how much redder than the
# skin round them they are.
LIPS = (0.885, 0.47, 0.945, 0.56)
LIPS_RED = (0.36, 0.52)
ROUGHNESS = {"skin": 0.6, "lips": 0.36, "scalp": 0.85}
# How much a crease (darker than round it) is rougher, and a raised place smoother.
ROUGHNESS_DETAIL = 2.2


def files(out_dir, name):
    if name == SKIN:
        return [os.path.join(out_dir, f"skin_{part}.webp") for part in ("albedo", "normal", "roughness")]
    return [os.path.join(out_dir, name + suffix) for suffix in (".glb", "_albedo.webp", "_normal.webp", "_light.webp")]


def save(image, path):
    image.filepath_raw = path
    image.file_format = "WEBP"
    image.save(quality=WEBP_QUALITY)


def save_pixels(rgb, path):
    """[rgb] (rows from the top, 0..1 as they are to be stored) as a WebP file."""
    height, width = rgb.shape[:2]
    image = bpy.data.images.new(os.path.basename(path), width, height, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    rgba = numpy.ones((height, width, 4), dtype=numpy.float32)
    rgba[..., :3] = numpy.clip(rgb, 0.0, 1.0)
    image.pixels.foreach_set(rgba[::-1].ravel())
    save(image, path)
    bpy.data.images.remove(image)


# --- The skin ----------------------------------------------------------------


def luminance(rgb):
    return rgb @ numpy.array([0.299, 0.587, 0.114], dtype=numpy.float32)


def linear(rgb):
    return numpy.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)


def display(rgb):
    rgb = numpy.clip(rgb, 0.0, 1.0)
    return numpy.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * rgb ** (1.0 / 2.4) - 0.055)


def blur(values, sigma):
    """About a Gaussian blur: three box means."""
    radius = max(1, round(sigma * 0.97))
    for _ in range(3):
        values = body.box_mean(values.astype(numpy.float64), radius)
    return values


def smooth(values, low, high):
    share = numpy.clip((values - low) / (high - low), 0.0, 1.0)
    return share * share * (3.0 - 2.0 * share)


def skin_islands(size):
    """Where the Body has skin in the texture (rows from the top), without the outermost
    pixels, which the skins paint darker."""
    bpy.ops.wm.read_homefile(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(body.DEFAULT_OUT, "base_body.glb"))
    mesh = bpy.data.objects["Body"].data
    mesh.calc_loop_triangles()
    uvs = numpy.zeros(len(mesh.loops) * 2)
    mesh.uv_layers[0].data.foreach_get("uv", uvs)
    loops = numpy.zeros(len(mesh.loop_triangles) * 3, dtype=int)
    mesh.loop_triangles.foreach_get("loops", loops)
    corners = uvs.reshape(-1, 2)[loops].reshape(-1, 3, 2)
    corners = numpy.stack([corners[..., 0], 1.0 - corners[..., 1]], axis=-1) * size
    inside = numpy.zeros((size, size), dtype=bool)
    for a, b, c in corners:
        low = numpy.clip(numpy.floor(numpy.minimum(numpy.minimum(a, b), c)).astype(int), 0, size - 1)
        high = numpy.clip(numpy.ceil(numpy.maximum(numpy.maximum(a, b), c)).astype(int), 0, size - 1)
        y, x = numpy.mgrid[low[1]:high[1] + 1, low[0]:high[0] + 1] + 0.5
        area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(area) < 1e-9:
            continue
        u = ((b[0] - x) * (c[1] - y) - (b[1] - y) * (c[0] - x)) / area
        v = ((c[0] - x) * (a[1] - y) - (c[1] - y) * (a[0] - x)) / area
        inside[low[1]:high[1] + 1, low[0]:high[0] + 1] |= (u >= -1e-3) & (v >= -1e-3) & (u + v <= 1.001)
    return body.box_mean(inside.astype(numpy.float64), SEAM) > 0.999


def filled(values, inside):
    """[values] with what lies outside [inside] taken from the nearest skin, so that no filter
    draws the background in over a seam."""
    out = values.astype(numpy.float64) * inside[..., None]
    known = inside.astype(numpy.float64)
    todo = ~inside
    for sigma in (2, 6, 20, 80):
        weight = blur(known, sigma)
        near = blur(out * known[..., None], sigma) / numpy.maximum(weight, 1e-9)[..., None]
        now = todo & (weight > 1e-3)
        out[now] = near[now]
        todo = todo & ~now
        known = (~todo).astype(numpy.float64)
    out[todo] = values[inside].mean(0)
    return out.astype(numpy.float32)


def calm(rgb):
    """The guided filter, guided by the brightness: flat where it varies little, and as it was
    at its edges."""
    guide = luminance(rgb).astype(numpy.float64)
    rgb = rgb.astype(numpy.float64)
    mean = body.box_mean(guide, CALM_RADIUS)
    variance = body.box_mean(guide * guide, CALM_RADIUS) - mean * mean
    means = body.box_mean(rgb, CALM_RADIUS)
    along = body.box_mean(rgb * guide[..., None], CALM_RADIUS) - means * mean[..., None]
    slope = along / (variance + CALM_LEAST ** 2)[..., None]
    rest = means - slope * mean[..., None]
    return body.box_mean(slope, CALM_RADIUS) * guide[..., None] + body.box_mean(rest, CALM_RADIUS)


def build_skin(out_dir):
    skins = [body.load_rgba(body.asset_path(path), body.SKIN_SIZE)[..., :3] for path in body.SKIN_TEXTURES]
    skin = sum(skins) / len(skins)
    size = body.SKIN_SIZE
    inside = skin_islands(size)
    skin = filled(skin, inside)

    # How dark a place is next to what is round it, without the large patches of colour.
    bright = luminance(skin)
    detail = blur(bright, DETAIL_SIZES[0]) - blur(bright, DETAIL_SIZES[1])
    # The scalp's shaved hair is a colour, not a relief.
    saturation = blur((skin.max(-1) - skin.min(-1)) / numpy.maximum(skin.max(-1), 1e-4), 8.0)
    scalp = smooth(saturation, 0.42, 0.52) * smooth(-blur(bright, 8.0), -0.66, -0.56)
    columns = numpy.arange(size)[None, :] / size
    scalp = blur(scalp * (columns > 0.63), 12.0)
    detail = DETAIL_MOST * numpy.tanh(detail / DETAIL_MOST) * (1.0 - scalp)

    colour = calm(skin)
    grey = luminance(colour.astype(numpy.float32))[..., None]
    colour = grey + (colour - grey) * SKIN_SATURATION
    approved = body.load_rgba(os.path.join(body.DEFAULT_OUT, "skin_albedo.png"))[..., :3]
    colour = linear(numpy.clip(colour, 0.0, 1.0))
    colour *= linear(approved)[inside].mean(0) / colour[inside].mean(0)
    save_pixels(display(colour), files(out_dir, SKIN)[0])

    # Rows go down and the map's green goes up.
    down, across = numpy.gradient(detail * DETAIL_DEPTH)
    normal = numpy.stack([-across, down, numpy.ones_like(down)], axis=-1)
    normal /= numpy.linalg.norm(normal, axis=-1, keepdims=True)
    save_pixels(normal * 0.5 + 0.5, files(out_dir, SKIN)[1])

    left, top, right, bottom = (round(share * size) for share in LIPS)
    red = blur((skin[..., 0] - skin[..., 1]) / numpy.maximum(skin[..., 0], 1e-4), 2.0)
    lips = numpy.zeros_like(red)
    lips[top:bottom, left:right] = smooth(red[top:bottom, left:right], *LIPS_RED)
    rough = numpy.full((size, size), ROUGHNESS["skin"])
    rough += (ROUGHNESS["scalp"] - rough) * scalp
    rough += (ROUGHNESS["lips"] - rough) * lips
    rough = numpy.clip(rough - detail * ROUGHNESS_DETAIL, 0.2, 1.0)
    save_pixels(numpy.repeat(rough[..., None], 3, axis=-1), files(out_dir, SKIN)[2])
    print(f"{PROG}: {SKIN}: {size} x {size} px")


# --- The props ---------------------------------------------------------------


def channel(image, which=0):
    pixels = numpy.zeros(image.size[0] * image.size[1] * 4, dtype=numpy.float32)
    image.pixels.foreach_get(pixels)
    return pixels.reshape(-1, 4)[:, which]


def build_prop(name, raw_dir, out_dir):
    batch = cleanup.batches.load(BATCH)
    image = next(image for image in batch.images() if image["asset"]["id"] == PROPS[name]["asset"])
    s = dict(cleanup.settings(batch, image, 0.0), texture_size=TEXTURE_SIZE)
    glb, albedo_path, normal_path, light_path = files(out_dir, name)

    bpy.ops.wm.read_homefile(use_empty=True)
    raw = cleanup.import_raw(bpy, os.path.join(raw_dir, name + ".glb"))
    rotation, how, walls = cleanup.orient(bpy, raw, s)
    cleanup.normalise(raw, rotation, s)
    raw_triangles = cleanup.triangles(raw)
    cleanup.shade(raw, None)

    shell = cleanup.remeshed(bpy, raw, SHELL_VOXELS, name + "_shell")
    cleanup.drop_fragments(shell)
    cleanup.triangulate(shell)
    model = cleanup.decimated(bpy, shell, PROPS[name]["triangles"], name)
    model.name = model.data.name = name
    cleanup.unwrap(bpy, model)
    cleanup.shade(model, 40.0)

    baker = cleanup.Baker(bpy, model, s, 0.002 * s["size_m"])
    materials = list(raw.data.materials) or [None]

    def bake(socket, data=True):
        cleanup.set_materials(raw, [cleanup.emission_material(
            bpy, f"{name}_{socket}", lambda n, l, m=m: cleanup.source_channel(bpy, m, socket, n, l)) for m in materials])
        return baker.bake(raw, f"{name}_{socket}", data=data)

    albedo = bake("Base Color", data=False)
    rough, metal = bake("Roughness"), bake("Metallic")
    normal = baker.bake(raw, name + "_normal", kind="NORMAL")

    def occlusion(nodes, links):
        node = nodes.new("ShaderNodeAmbientOcclusion")
        node.only_local = True
        node.samples = cleanup.AO_SAMPLES
        node.inputs["Distance"].default_value = cleanup.AO_DISTANCE * s["size_m"]
        return node.outputs["AO"]

    cleanup.set_materials(shell, [cleanup.emission_material(bpy, name + "_occlusion", occlusion)])
    open_sky = baker.bake(shell, name + "_occlusion")

    save(albedo, albedo_path)
    save(normal, normal_path)
    metal = channel(metal)
    if PROPS[name].get("brown_is_wood"):
        metal = metal * smooth(channel(albedo, 1) / numpy.maximum(channel(albedo), 1e-3), *BROWN)
    light = numpy.stack([channel(open_sky), channel(rough), metal], axis=-1)
    save_pixels(light.reshape(TEXTURE_SIZE, TEXTURE_SIZE, 3)[::-1], light_path)

    material = cleanup.new_material(bpy, name + "_material")
    cleanup.set_materials(model, [material])
    cleanup.select_only(bpy, [model], model)
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_materials="EXPORT", export_image_format="NONE",
                              export_tangents=True)
    print(f"{PROG}: {name}: {raw_triangles} triangles -> {cleanup.triangles(model)}; {how}")


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--in", dest="raw_dir", help="the raw models")
    parser.add_argument("--out", default=DEFAULT_OUT, help="where the assets go (default assets/light_trial)")
    asset_manifest.add_arguments(parser)
    return parser.parse_args(argv)


def main():
    args = parse_args()
    out_dir = os.path.abspath(args.out)
    raw_dir = args.raw_dir or os.path.join(os.environ.get("RPG_ASSET_DATA") or os.path.join(REPO, "asset_runs"),
                                           "test3d_01", "models")
    names = [SKIN, *PROPS]
    unknown = [name for name in args.only or [] if name not in names]
    if unknown:
        sys.exit(f"{PROG}: no asset \"{unknown[0]}\" (expected one of {', '.join(names)})")
    chosen, manifest = args.only or names, None
    if out_dir == DEFAULT_OUT:
        manifest = asset_manifest.Manifest()
        owned = {name: [asset_manifest.res_path(path) for path in files(out_dir, name)] for name in names}
        chosen = manifest.select(PROG, owned, args)
    os.makedirs(out_dir, exist_ok=True)
    for name in chosen:
        if name == SKIN:
            build_skin(out_dir)
        else:
            build_prop(name, raw_dir, out_dir)
        if manifest is not None:
            manifest.record(owned[name], asset_manifest.tool_path(__file__))


if __name__ == "__main__":
    main()

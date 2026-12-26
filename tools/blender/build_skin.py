"""Builds the skin of the base body (docs/design/art-direction.md, "The painterly character
material"), three textures beside it in assets/characters/base_body/:

    tools/blender/run.sh tools/blender/build_skin.py [--only skin] [--force] [--out DIR]

- skin_albedo.webp: two MPFB skins, averaged, and then only calmed: a filter that keeps edges takes away
  pores and freckles. Where the body is plain (build_base_body.PLAIN) it is as the skin round it. There is no paint filter over it. Its mean colour is MEAN_COLOUR, so that a skin
  tint gives the skin that the character creator shows, whatever is changed here.
- skin_normal.webp: lips, lids, knuckles and creases, from the light and dark of the skins.
- skin_roughness.webp: the lips shine more than the skin, the scalp not at all.

The three are one asset, "skin", in tools/asset_manifest.json. It reads the approved body's UV layout from
base_body.glb, so it runs after tools/blender/build_base_body.py. The skins are in the CC0 MakeHuman system
assets pack; see docs/design/tech.md.
"""

import argparse
import os
import sys

import bpy
import numpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_manifest  # noqa: E402
import build_base_body as body  # noqa: E402

PROG = "build_skin.py"
ASSET_ID = "skin"
FILES = ("skin_albedo.webp", "skin_normal.webp", "skin_roughness.webp")
WEBP_QUALITY = 92
# The mean of these two, so it is neither male nor female.
SKIN_TEXTURES = [
    "skins/young_caucasian_male/young_lightskinned_male_diffuse.png",
    "skins/young_caucasian_female/young_lightskinned_female_diffuse.png",
]
SKIN_SIZE = 2048
# Linear, over the skin's islands: that of the texture it had until #317.
MEAN_COLOUR = numpy.array([0.69207, 0.35272, 0.21788])

# This many pixels along the edge of the skin's islands are painted anew from what is inside.
SEAM = 3
# The skin. The calming is a guided filter: within CALM_RADIUS pixels, variation of the
# brightness under CALM_LEAST (a standard deviation) goes, and stronger edges stay.
CALM_RADIUS = 7
CALM_LEAST = 0.035
SKIN_SATURATION = 1.3
# From this share of the texture's width on lies the head. What is left of it is evened out: patches of
# colour of this size, in pixels, lose this share of what sets them apart.
HEAD_FROM = 0.63
EVEN_SIZE = 40.0
EVEN = 0.7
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
    pixels, which the skins paint darker; and where that is to be plain."""
    bpy.ops.wm.read_homefile(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(body.DEFAULT_OUT, "base_body.glb"))
    mesh = bpy.data.objects["Body"].data
    mesh.calc_loop_triangles()
    uvs = numpy.zeros(len(mesh.loops) * 2)
    mesh.uv_layers[0].data.foreach_get("uv", uvs)
    loops = numpy.zeros(len(mesh.loop_triangles) * 3, dtype=int)
    mesh.loop_triangles.foreach_get("loops", loops)
    vertices = numpy.zeros(len(mesh.loops), dtype=int)
    mesh.loops.foreach_get("vertex_index", vertices)
    plain = body.plain_vertices(body.coords(mesh))[vertices[loops]].reshape(-1, 3).any(axis=1)
    corners = uvs.reshape(-1, 2)[loops].reshape(-1, 3, 2)
    corners = numpy.stack([corners[..., 0], 1.0 - corners[..., 1]], axis=-1) * size
    inside = numpy.zeros((size, size), dtype=bool)
    plain_there = numpy.zeros((size, size), dtype=bool)
    for (a, b, c), is_plain in zip(corners, plain):
        low = numpy.clip(numpy.floor(numpy.minimum(numpy.minimum(a, b), c)).astype(int), 0, size - 1)
        high = numpy.clip(numpy.ceil(numpy.maximum(numpy.maximum(a, b), c)).astype(int), 0, size - 1)
        y, x = numpy.mgrid[low[1]:high[1] + 1, low[0]:high[0] + 1] + 0.5
        area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(area) < 1e-9:
            continue
        u = ((b[0] - x) * (c[1] - y) - (b[1] - y) * (c[0] - x)) / area
        v = ((c[0] - x) * (a[1] - y) - (c[1] - y) * (a[0] - x)) / area
        covered = (u >= -1e-3) & (v >= -1e-3) & (u + v <= 1.001)
        inside[low[1]:high[1] + 1, low[0]:high[0] + 1] |= covered
        if is_plain:
            plain_there[low[1]:high[1] + 1, low[0]:high[0] + 1] |= covered
    return body.box_mean(inside.astype(numpy.float64), SEAM) > 0.999, plain_there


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


def build(paths):
    skins = [body.load_rgba(body.asset_path(path), SKIN_SIZE)[..., :3] for path in SKIN_TEXTURES]
    skin = sum(skins) / len(skins)
    size = SKIN_SIZE
    inside, plain = skin_islands(size)
    skin = filled(skin, inside & ~plain)

    # How dark a place is next to what is round it, without the large patches of colour.
    bright = luminance(skin)
    detail = blur(bright, DETAIL_SIZES[0]) - blur(bright, DETAIL_SIZES[1])
    # The scalp's shaved hair is a colour, not a relief.
    saturation = blur((skin.max(-1) - skin.min(-1)) / numpy.maximum(skin.max(-1), 1e-4), 8.0)
    scalp = smooth(saturation, 0.42, 0.52) * smooth(-blur(bright, 8.0), -0.66, -0.56)
    columns = numpy.arange(size)[None, :] / size
    scalp = blur(scalp * (columns > HEAD_FROM), 12.0)
    detail = DETAIL_MOST * numpy.tanh(detail / DETAIL_MOST) * (1.0 - scalp)

    colour = calm(skin)
    grey = luminance(colour.astype(numpy.float32))[..., None]
    colour = grey + (colour - grey) * SKIN_SATURATION
    colour = linear(numpy.clip(colour, 0.0, 1.0))
    colour *= MEAN_COLOUR / colour[inside].mean(0)
    # The skins have legs that are much redder and darker than the rest: against the whites of a village
    # and the green of a meadow that shows from far off. The head keeps its colours.
    trunk = inside & (columns < HEAD_FROM)
    weight = blur(trunk.astype(numpy.float64), EVEN_SIZE)[..., None]
    patches = numpy.stack([blur(colour[..., i] * trunk, EVEN_SIZE) for i in range(3)], axis=-1)
    mean = colour[trunk].mean(0)
    patches = numpy.where(weight > 0.02, patches / numpy.maximum(weight, 0.02), mean)
    share = EVEN * (1.0 - smooth(columns, HEAD_FROM - 0.01, HEAD_FROM + 0.01))[..., None]
    colour *= (mean / patches) ** share
    save_pixels(display(colour), paths[0])

    # Rows go down and the map's green goes up.
    down, across = numpy.gradient(detail * DETAIL_DEPTH)
    normal = numpy.stack([-across, down, numpy.ones_like(down)], axis=-1)
    normal /= numpy.linalg.norm(normal, axis=-1, keepdims=True)
    save_pixels(normal * 0.5 + 0.5, paths[1])

    left, top, right, bottom = (round(share * size) for share in LIPS)
    red = blur((skin[..., 0] - skin[..., 1]) / numpy.maximum(skin[..., 0], 1e-4), 2.0)
    lips = numpy.zeros_like(red)
    lips[top:bottom, left:right] = smooth(red[top:bottom, left:right], *LIPS_RED)
    rough = numpy.full((size, size), ROUGHNESS["skin"])
    rough += (ROUGHNESS["scalp"] - rough) * scalp
    rough += (ROUGHNESS["lips"] - rough) * lips
    rough = numpy.clip(rough - detail * ROUGHNESS_DETAIL, 0.2, 1.0)
    save_pixels(numpy.repeat(rough[..., None], 3, axis=-1), paths[2])


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--out", default=body.DEFAULT_OUT, help="where the textures go (default assets/characters/base_body)")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args(argv)
    out_dir = os.path.abspath(args.out)
    paths = [os.path.join(out_dir, name) for name in FILES]
    manifest = None
    if out_dir == body.DEFAULT_OUT:
        manifest = asset_manifest.Manifest()
        owned = {ASSET_ID: [asset_manifest.res_path(path) for path in paths]}
        if not manifest.select(PROG, owned, args):
            return
    elif args.only and args.only != [ASSET_ID]:
        sys.exit(f"{PROG}: no asset \"{args.only[0]}\" (expected {ASSET_ID})")
    os.makedirs(out_dir, exist_ok=True)
    build(paths)
    if manifest is not None:
        manifest.record(owned[ASSET_ID], asset_manifest.tool_path(__file__))
    print(f"{PROG}: wrote {', '.join(FILES)} to {out_dir}")


if __name__ == "__main__":
    main()

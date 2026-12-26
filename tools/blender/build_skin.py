"""Builds the skin of the base body (docs/design/art-direction.md, "Painterly character materials"), ten
textures beside it in assets/characters/base_body/, which scenes/characters/painterly_skin.gdshader puts together:

    tools/blender/run.sh tools/blender/build_skin.py [--only skin] [--force] [--out DIR]

- skin_albedo.webp: two MPFB skins, averaged, and calmed a little by a filter that keeps edges. Both sides of
  every seam are made alike, and the colour varies over the body: redder where blood shows (the nose, ears,
  knuckles, elbows, knees), with faint veins and patches. Where the body is plain (build_base_body.PLAIN) it is
  as the skin round it. Its mean colour is MEAN_COLOUR, so that a skin tint gives the skin that the character
  creator shows, whatever is changed here.
- skin_normal.webp: lips, lids, knuckles and creases, from the light and dark of the skins; and the navel.
- skin_surface.webp: red how much its pores show, green its roughness (the lips shine more than the skin, the
  scalp not at all), blue how much the sun reaches it, alpha the patches in which it dries.
- skin_form.png: the muscles (red and green) and the bones (blue and alpha) that show through it, as slopes,
  sculpted in numbers (skin_form.py). The game shows as much of each as the character has.
- skin_masks.png: how light each place is for those muscles (red) and bones (green), blood (blue) and how
  thin the skin is, where light comes through (alpha).
- skin_detail.png: a tile of skin from very near, that repeats: furrows and pores.
- What one character has and another has not (skin_marks.py), of which the game shows what each has:
  skin_marks.png, red the freckles, green the moles and the scars; skin_hair.png the body hair, without the head (HAIR_PART); skin_where.png, which is
  small and is not smoothed, red which mole is near, green which scar, blue where hair grows and what is the face; and
  skin_age.png, of the head alone (AGE_PART), the slopes of an old face's lines (red and green), how light they are
  (blue) and its spots (alpha).

All of what is made here, and not taken from the skins, is made in space (skin_surface.py), so it has no seams.

The ten are one asset, "skin", in tools/asset_manifest.json. It reads the body from base_body.glb, so it runs
after tools/blender/build_base_body.py. The skins are in the CC0 MakeHuman system assets pack; see
docs/design/tech.md.
"""

import argparse
import copy
import os
import sys

import bpy
import numpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_manifest  # noqa: E402
import build_base_body as body  # noqa: E402
import skin_form  # noqa: E402
import skin_marks  # noqa: E402
import skin_surface  # noqa: E402

PROG = "build_skin.py"
ASSET_ID = "skin"
FILES = ("skin_albedo.webp", "skin_normal.webp", "skin_surface.webp", "skin_form.png", "skin_masks.png", "skin_detail.png",
         "skin_marks.png", "skin_hair.png", "skin_where.png", "skin_age.png")
WEBP_QUALITY = 92
# The mean of these two, so it is neither male nor female.
SKIN_TEXTURES = [
    "skins/young_caucasian_male/young_lightskinned_male_diffuse.png",
    "skins/young_caucasian_female/young_lightskinned_female_diffuse.png",
]
SKIN_SIZE = 2048
# How far outside its islands each texture goes on, in pixels; the form is blurred over less than a third of it.
SKIN_MARGIN = 16
FORM_SIZE = 1024
FORM_MARGIN = 12
# The steepest slope that skin_form.png holds: FORM_STEEPEST in painterly_skin.gdshader.
FORM_STEEPEST = 0.6
# A pixel of skin_where.png is this many of the marks' wide.
WHERE_STEP = 4
# The part of the texture that skin_age.png shows, as shares: (left, top, right, bottom); age_part in the shader.
AGE_PART = (0.63, 0.16, 1.0, 0.86)
AGE_SIZE = 1024
# The same for skin_hair.png, which is all but the head: hair_part.
HAIR_PART = (0.0, 0.10, 0.66, 1.0)
HAIR_SIZE = 2048
# Linear, over the skin's islands: that of the texture it had until #317.
MEAN_COLOUR = numpy.array([0.69207, 0.35272, 0.21788])

# This many pixels along the edge of the skin's islands are painted anew from what is inside.
SEAM = 3
# The skin. The calming is a guided filter: within CALM_RADIUS pixels, variation of the
# brightness under CALM_LEAST (a standard deviation) goes, and stronger edges stay.
CALM_RADIUS = 7
CALM_LEAST = 0.016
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
ROUGHNESS = {"skin": 0.58, "lips": 0.36, "scalp": 0.85, "dry": 0.70, "oily": 0.46}
# How much a crease (darker than round it) is rougher, and a raised place smoother.
ROUGHNESS_DETAIL = 2.2
# This many times build_base_body.PLAIN's radii the skins' own colour is left out.
PLAIN_AREA = 1.35
# Two sides of a seam are compared over this many pixels (a standard deviation).
SEAM_BLUR = 5.0
# The relief that the skins have fades out towards a seam over about this many pixels.
SEAM_FADE = 6.0
# What a full share of blood or a vein multiplies the skin with (linear), and how much of the blood there is by itself.
BLOOD = numpy.array([1.0, 0.70, 0.68])
BLOOD_SHARE = 0.75
VEINS = numpy.array([0.93, 0.975, 0.99])
# Patches over the body: how large (metres), how much redder or yellower, and how much lighter or darker.
MOTTLED = [(0.055, 0.045, 0.020), (0.016, 0.040, 0.014), (0.005, 0.030, 0.014)]
# The patches in which water and mud leave the skin: how large (metres), and how much of each.
PATCHES = [(0.075, 0.5), (0.030, 0.3), (0.011, 0.2)]
# The tile of skin from near: painterly_skin.gdshader has its size on the body.
DETAIL_SIZE = 512
DETAIL_CELLS = 42
DETAIL_RELIEF = 2.2


def save(image, path):
    image.filepath_raw = path
    image.file_format = "WEBP"
    image.save(quality=WEBP_QUALITY)


def save_pixels(rgb, path):
    """[rgb] (rows from the top, 0..1 as they are to be stored) as a WebP file. It can have a fourth channel."""
    height, width, channels = rgb.shape
    image = bpy.data.images.new(os.path.basename(path), width, height, alpha=channels == 4)
    image.colorspace_settings.name = "Non-Color"
    image.alpha_mode = "CHANNEL_PACKED"
    rgba = numpy.ones((height, width, 4), dtype=numpy.float32)
    rgba[..., :channels] = numpy.clip(rgb, 0.0, 1.0)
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


NOISE_TURNED = numpy.array([[0.36, 0.48, -0.8], [-0.8, 0.6, 0.0], [0.48, 0.64, 0.6]])


def noise(points, size, seed):
    """Smooth noise in space, about -1 to 1, with patches of [size] metres. The same place has the same everywhere."""
    # Turned, or its patches would lie along the body.
    at = points @ NOISE_TURNED / size + 100.0
    corner = numpy.floor(at).astype(numpy.int64)
    share = at - corner
    share = share * share * (3.0 - 2.0 * share)
    out = numpy.zeros(len(points))
    for step in range(8):
        off = numpy.array([step & 1, step >> 1 & 1, step >> 2 & 1])
        cell = corner + off
        mixed = (cell[:, 0] * 73856093 ^ cell[:, 1] * 19349663 ^ cell[:, 2] * 83492791 ^ seed * 2654435761) & 0xFFFFFFFF
        mixed = (mixed ^ mixed >> 15) * 2246822519 & 0xFFFFFFFF
        mixed = (mixed ^ mixed >> 13) * 3266489917 & 0xFFFFFFFF
        value = (mixed ^ mixed >> 16) / 2.0 ** 31 - 1.0
        out += value * numpy.where(off, share, 1.0 - share).prod(axis=1)
    return out


def cells(size, across, seed):
    """A repeating pattern of uneven cells, [across] of them each way, in a picture of [size]: (how far each pixel
    is from its cell's middle, from the border to the next one, and a number of its own for each cell)."""
    rng = numpy.random.default_rng(seed)
    middles = rng.uniform(0.08, 0.92, (across, across, 2))
    own = rng.uniform(-1.0, 1.0, (across, across))
    y, x = numpy.mgrid[0:size, 0:size].astype(numpy.float64) * across / size
    row, column = numpy.floor(y).astype(int), numpy.floor(x).astype(int)
    first = numpy.full((size, size), 9.0)
    second = numpy.full((size, size), 9.0)
    number = numpy.zeros((size, size))
    for down in range(-2, 3):
        for right in range(-2, 3):
            r, c = (row + down) % across, (column + right) % across
            far = numpy.hypot(y - row - down - middles[r, c, 0], x - column - right - middles[r, c, 1])
            nearer = far < first
            second = numpy.where(nearer, first, numpy.minimum(second, far))
            number = numpy.where(nearer, own[r, c], number)
            first = numpy.where(nearer, far, first)
    return first, second - first, number


def patches(size, across, seed):
    """Smooth noise that repeats, about -1 to 1, with [across] patches each way."""
    values = numpy.random.default_rng(seed).uniform(-1.0, 1.0, (across, across))
    at = numpy.arange(size) * across / size
    low = numpy.floor(at).astype(int)
    share = at - low
    share = share * share * (3.0 - 2.0 * share)
    rows = values[low] * (1.0 - share)[:, None] + values[(low + 1) % across] * share[:, None]
    return rows[:, low] * (1.0 - share) + rows[:, (low + 1) % across] * share


def build_detail(path):
    """The skin from very near, a tile that repeats: fine furrows between uneven little fields, and
    pores where some of them meet. Red and green are its slope, and blue how open each place is."""
    size = DETAIL_SIZE
    _, border, number = cells(size, DETAIL_CELLS, 301)
    fields = smooth(border, 0.0, 0.42) + 0.22 * number
    _, coarse, _ = cells(size, DETAIL_CELLS // 3, 302)
    fields += 0.55 * smooth(coarse, 0.0, 0.35)
    far, _, own = cells(size, DETAIL_CELLS // 2, 303)
    pores = numpy.where(own > -0.1, numpy.exp(-(far / 0.17) ** 2), 0.0)
    height = fields - 1.5 * pores + 0.5 * patches(size, 14, 304) + 0.35 * patches(size, 31, 305)
    for axis in (0, 1):
        height = (numpy.roll(height, 1, axis) + 2.0 * height + numpy.roll(height, -1, axis)) / 4.0
    down = (numpy.roll(height, -1, 0) - numpy.roll(height, 1, 0)) / 2.0
    across = (numpy.roll(height, -1, 1) - numpy.roll(height, 1, 1)) / 2.0
    slope = numpy.stack([-across, down], axis=-1) * DETAIL_RELIEF
    slope /= numpy.sqrt(1.0 + (slope ** 2).sum(axis=-1, keepdims=True))
    open_there = numpy.clip(0.35 + 0.65 * smooth(border, 0.0, 0.3) - 0.8 * pores, 0.0, 1.0)
    body.write_png(path, numpy.concatenate([slope * 0.5 + 0.5, open_there[..., None], numpy.ones((size, size, 1))], axis=-1))


def build_form(surface, paths):
    """The muscles and the bones that show, as slopes, and the masks."""
    pixels = skin_surface.Pixels(surface, FORM_SIZE, FORM_MARGIN)
    form = skin_form.Form(pixels, body.PLAIN)
    slopes = numpy.concatenate([pixels.slopes(form.muscle), pixels.slopes(form.bone)], axis=-1)
    body.write_png(paths[0], filled(pixels.image(numpy.clip(slopes / FORM_STEEPEST, -1.0, 1.0) * 0.5 + 0.5), pixels.inside))
    tone = skin_form.Tone(form)
    masks = numpy.stack([form.shade(form.muscle, 9.0, 0.0022), form.shade(form.bone, 7.0, 0.0016), tone.blood, tone.thin], axis=-1)
    body.write_png(paths[1], filled(pixels.image(masks), pixels.inside))


def part_of(surface, part, size):
    """The form of the skin on a texture of its own, of [size], which shows [part] of the others."""
    left, top, right, bottom = part
    uv = (surface.uv - (left, top)) / (right - left, bottom - top)
    within = ((uv > 0.0) & (uv < 1.0)).all(axis=(1, 2))
    some = copy.copy(surface)
    some.corners, some.uv = surface.corners[within], uv[within]
    return skin_form.Form(skin_surface.Pixels(some, size, FORM_MARGIN), body.PLAIN)


def build_marks(form, paths):
    """Freckles, moles, scars and body hair."""
    pixels = form.pixels
    marks = skin_marks.Marks(form, noise)
    nothing = numpy.zeros_like(marks.freckles)
    body.write_png(paths[0], opaque(pixels.image(numpy.stack([marks.freckles, marks.raised, nothing], axis=-1))))
    where = numpy.stack([numpy.where(marks.mole > 0.0, 1.0 + marks.mole * 253.0, 0.0), marks.scar, marks.region], axis=-1) / 255.0
    middle = WHERE_STEP // 2
    body.write_png(paths[1], opaque(pixels.image(where)[middle::WHERE_STEP, middle::WHERE_STEP]))


def build_hair(surface, path):
    """The body hair, on a texture without the head, so that a hair is a little finer."""
    form = part_of(surface, HAIR_PART, HAIR_SIZE)
    hair = skin_marks.Marks(form, noise, HAIR_PART).hair()
    nothing = numpy.zeros_like(hair)
    body.write_png(path, opaque(form.pixels.image(numpy.stack([hair, nothing, nothing], axis=-1))))


def build_age(surface, path):
    """The lines of an old face, on a texture of the head alone."""
    form = part_of(surface, AGE_PART, AGE_SIZE)
    pixels = form.pixels
    age = skin_marks.Age(form, noise)
    slopes = numpy.clip(pixels.slopes(age.relief) / FORM_STEEPEST, -1.0, 1.0) * 0.5 + 0.5
    picture = numpy.concatenate([slopes, form.shade(age.relief, 6.0, 0.0011)[:, None], age.spots[:, None]], axis=-1)
    body.write_png(path, filled(pixels.image(picture), pixels.inside))


def opaque(rgb):
    return numpy.concatenate([rgb, numpy.ones_like(rgb[..., :1])], axis=-1)


def build(paths):
    surface = skin_surface.Body(os.path.join(body.DEFAULT_OUT, "base_body.glb"))
    build_detail(paths[5])
    build_form(surface, paths[3:5])
    build_hair(surface, paths[7])
    build_age(surface, paths[9])

    skins = [body.load_rgba(body.asset_path(path), SKIN_SIZE)[..., :3] for path in SKIN_TEXTURES]
    skin = sum(skins) / len(skins)
    size = SKIN_SIZE
    pixels = skin_surface.Pixels(surface, size, SKIN_MARGIN)
    # Without the outermost pixels, which the skins paint darker.
    inside = body.box_mean(pixels.inside.astype(numpy.float64), SEAM) > 0.999
    plain = pixels.image(numpy.any([numpy.linalg.norm(pixels.points - numpy.array([x, z, -y]), axis=1) < PLAIN_AREA * radius
                                    for (x, y, z), radius in body.PLAIN], axis=0), 0.0) > 0.5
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
    # The skins are painted darker towards the edge of an island, which is no relief either.
    detail *= smooth(blur(pixels.inside.astype(numpy.float64), SEAM_FADE), 0.6, 0.95)

    form = skin_form.Form(pixels, body.PLAIN)
    tone = skin_form.Tone(form)
    build_marks(form, [paths[6], paths[8]])

    colour = calm(skin)
    grey = luminance(colour.astype(numpy.float32))[..., None]
    colour = grey + (colour - grey) * SKIN_SATURATION
    colour = linear(numpy.clip(colour, 0.0, 1.0))
    colour *= MEAN_COLOUR / colour[inside].mean(0)
    # The skins have legs that are much redder and darker than the rest: against the whites of a village
    # and the green of a meadow that shows from far off. The head keeps its colours.
    trunk = inside & (columns < HEAD_FROM)
    weight = blur(trunk.astype(numpy.float64), EVEN_SIZE)[..., None]
    patch = numpy.stack([blur(colour[..., i] * trunk, EVEN_SIZE) for i in range(3)], axis=-1)
    mean = colour[trunk].mean(0)
    patch = numpy.where(weight > 0.02, patch / numpy.maximum(weight, 0.02), mean)
    share = EVEN * (1.0 - smooth(columns, HEAD_FROM - 0.01, HEAD_FROM + 0.01))[..., None]
    colour *= (mean / patch) ** share
    # The skins are not alike on both sides of a seam: down the back that was a light line (#301).
    colour = pixels.matched(colour, SEAM_BLUR)

    # What varies over the body: blood under thin skin, veins, and patches a little redder or yellower,
    # made in space, so no seam shows in them.
    change = numpy.log(BLOOD)[None] * tone.blood[:, None] * BLOOD_SHARE + numpy.log(VEINS)[None] * tone.veins[:, None]
    for index, (metres, redder, lighter) in enumerate(MOTTLED):
        change += (numpy.array([0.25, -1.0, -0.7])[None] * redder * noise(pixels.points, metres, 2 * index)[:, None]
                   + lighter * noise(pixels.points, metres, 2 * index + 1)[:, None])
    colour[pixels.rows, pixels.columns] *= numpy.exp(change)
    colour *= MEAN_COLOUR / colour[inside].mean(0)
    save_pixels(display(colour), paths[0])

    # Rows go down and the map's green goes up.
    down, across = numpy.gradient(detail * DETAIL_DEPTH)
    slopes = numpy.stack([-across, down], axis=-1)
    slopes[pixels.rows, pixels.columns] += pixels.slopes(skin_form.creases(form))
    normal = numpy.concatenate([slopes, numpy.ones_like(slopes[..., :1])], axis=-1)
    normal /= numpy.linalg.norm(normal, axis=-1, keepdims=True)
    save_pixels(normal * 0.5 + 0.5, paths[1])

    left, top, right, bottom = (round(share * size) for share in LIPS)
    red = blur((skin[..., 0] - skin[..., 1]) / numpy.maximum(skin[..., 0], 1e-4), 2.0)
    lips = numpy.zeros_like(red)
    lips[top:bottom, left:right] = smooth(red[top:bottom, left:right], *LIPS_RED)
    rough = numpy.full((size, size), ROUGHNESS["skin"])
    rough += pixels.image((ROUGHNESS["dry"] - ROUGHNESS["skin"]) * tone.dry + (ROUGHNESS["oily"] - ROUGHNESS["skin"]) * tone.oily
                          + 0.03 * noise(pixels.points, 0.02, 40))
    rough += (ROUGHNESS["scalp"] - rough) * scalp
    rough += (ROUGHNESS["lips"] - rough) * lips
    rough = numpy.clip(rough - detail * ROUGHNESS_DETAIL, 0.2, 1.0)
    # What comes from the skins is matched at the seams, as shares well above 0; the rest is alike there already.
    bare = (1.0 - 0.7 * lips) * (1.0 - scalp)
    bare, rough = numpy.moveaxis(pixels.matched(numpy.stack([bare, rough], axis=-1) * 0.8 + 0.2, SEAM_BLUR), -1, 0) / 0.8 - 0.25
    # In space, so that no seam shows while the skin dries. Not down to 0, where WebP drops the other channels.
    dries = 0.5 + 0.45 * sum(share * noise(pixels.points, metres, 60 + index)
                             for index, (metres, share) in enumerate(PATCHES))
    save_pixels(numpy.stack([pixels.image(tone.pores) * bare, rough, pixels.image(tone.sun), pixels.image(dries, 0.5)],
                            axis=-1), paths[2])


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

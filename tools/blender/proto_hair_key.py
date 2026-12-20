"""Option A of the hair prototypes (#179): cuts a hairstyle by colour out of an
AI bust whose mannequin is bright blue (the framing hair_on_blue_mannequin_3q,
asset_batches/hair_key_01.json), and fits it over a scalp cap.

    tools/blender/run.sh tools/blender/proto_hair_key.py --model FILE.glb --style ID --out DIR [--stand-in]

--model is a bust tools/blender/cleanup_generated.py cleaned (its LOD0 and its
<model>_albedo.png); --style the style it is of, whose name is in
tools/blender/hair/<id>.json (the game's procedural styles), and the name of
what it writes. What happens:

1. Key: how blue each texel is (blueness()). The mannequin's and the hair's
   blueness are the two heaps of its histogram; the threshold between them is
   found per bust (Otsu's), and nothing else tells hair from mannequin: no
   shape, no hairline, no hints. A bust whose heaps lie closer than
   MIN_APART is refused: its mannequin is not blue.
2. Cut: along the line where the faces' colour crosses the threshold. Pieces
   under fit_hair.py's SMALLEST_PIECE, and blue specks in the hair under its
   LARGEST_HOLE, go to what surrounds them; blue left in the hair is
   repainted grey. Nothing is cut at the shoulders.
3. Register: the mannequin's own surface, which the key found, is registered
   to fit_hair.py's template bust, and that to the base body's cranium.
4. Cap: hair_scalp.py's scalp cap, wherever the bust shows hair over the
   natural hairline (NATURAL_HAIRLINE), so no hole shows skin.
5. Fit: the hair is pushed clear of the skin, as fit_hair.py's is.

--stand-in takes a bust of the old, pale blue-grey mannequin
(hair_on_mannequin_3q) and paints that mannequin blue first, to try the tool
without a bust of the new framing.

Not chosen (#179): the game's hair is procedural (build_hair.py). It writes
an unskinned prototype, <out>/<id>.glb and its sidecar, for
tools/render_proto_hair.gd; #206 retires it.
"""

import argparse
import json
import os
import sys

import bpy
import numpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_base_body as body_build  # noqa: E402
import cleanup_generated as cleanup  # noqa: E402
import fit_gear  # noqa: E402
import fit_hair  # noqa: E402
import hair_scalp as proto_hair  # noqa: E402

PROG = "proto_hair_key.py"
HAIR = "hair"
# The least the mannequin's and the hair's blueness lie apart.
MIN_APART = 0.25
# Texels this dark (of 1) have no colour to speak of: they count as neither.
DARK = 0.04
# Where hair can grow: [azimuth, elevation], as a style's "hairline".
NATURAL_HAIRLINE = [[0, 24], [30, 22], [50, 16], [62, 0], [72, -14], [85, -18], [100, -20], [112, -36], [130, -50],
                    [180, -57]]
# The cap follows the hair as seen from outside, averaged over rays this many
# degrees apart.
CAP_RAYS = 3.0
# The cap shows through gaps in the hair, so it is painted almost as light.
CAP_OCCLUSION = 0.85
# The blueness just under the threshold over which despilled() fades in.
DESPILL_WIDTH = 0.1
STAND_IN_BLUE = (0.08, 0.22, 0.95)


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--model", metavar="FILE", required=True, help="the cleaned bust (.glb)")
    parser.add_argument("--style", metavar="ID", required=True, help="the style it is of (tools/blender/hair/)")
    parser.add_argument("--out", metavar="DIR", required=True, help="where to write the prototype; never assets/")
    parser.add_argument("--stand-in", action="store_true", help="paint the old, pale mannequin blue first")
    return parser.parse_args(argv)


def fail(message):
    sys.exit(f"{PROG}: {message}")


def blueness(rgb):
    """How blue [rgb] (..., 3) is: 1 pure blue, 0 grey, below 0 warm. The
    shade it is painted in hardly counts, until it is nearly black."""
    strongest = rgb.max(axis=-1)
    return (rgb[..., 2] - (rgb[..., 0] + rgb[..., 1]) / 2) / numpy.maximum(strongest, DARK)


def otsu(values, bins=128):
    """The threshold that parts [values] into the two tightest heaps."""
    count, edges = numpy.histogram(values, bins=bins)
    middle = (edges[:-1] + edges[1:]) / 2
    low = numpy.cumsum(count)
    high = low[-1] - low
    total = numpy.cumsum(count * middle)
    with numpy.errstate(divide="ignore", invalid="ignore"):
        between = low * high * (total / low - (total[-1] - total) / high) ** 2
    return float(middle[int(numpy.nanargmax(between))])


def key(blue, weight):
    """The threshold between hair and mannequin for the faces' [blue] ness,
    weighted by their area, and the two heaps' medians."""
    rng = numpy.random.default_rng(0)
    drawn = rng.choice(blue, 20000, p=weight / weight.sum())
    threshold = otsu(drawn)
    return threshold, float(numpy.median(drawn[drawn <= threshold])), float(numpy.median(drawn[drawn > threshold]))


def painted_blue(image):
    """The albedo [image] of a bust on the old mannequin, that mannequin
    blue: its pale blue-grey is cooler than the warm grey hair."""
    cool = blueness(image)
    share = numpy.clip((cool - otsu(cool)) / 0.02 + 0.5, 0.0, 1.0)[..., None]
    light = image.mean(axis=2, keepdims=True) / 0.6
    return image * (1 - share) + numpy.clip(numpy.array(STAND_IN_BLUE) * light, 0.0, 1.0) * share


def despilled(image, threshold):
    """The albedo [image] with what is bluer than [threshold] repainted in
    the hair's own grey, keeping its light and dark: the specks label()
    fills in, and the fringe of mannequin along the cut."""
    blue = blueness(image)
    light = image.mean(axis=2)
    hair, bald = blue <= threshold, blue > threshold
    if not hair.any() or not bald.any():
        return image
    tone = numpy.median(light[hair]) * numpy.clip(light / numpy.median(light[bald]), 0.6, 1.3)
    share = numpy.clip((blue - threshold) / DESPILL_WIDTH + 1.0, 0.0, 1.0)[..., None]
    return image * (1 - share) + tone[..., None] * share


def label(bust, image):
    """Each face's score (above 0: hair), which faces are hair, the faces'
    areas, and the threshold, the two heaps' medians and the share of the
    surface that is hair."""
    _, uvs, triangle_faces = fit_hair.face_samples(bust, fit_hair.FACE_SAMPLES)
    count = len(bust.data.polygons)
    samples = blueness(fit_hair.sample_image(image, uvs)).mean(axis=1)
    blue, per = numpy.zeros(count), numpy.zeros(count)
    numpy.add.at(blue, triangle_faces, samples)
    numpy.add.at(per, triangle_faces, 1)
    blue /= per
    area = numpy.empty(count)
    bust.data.polygons.foreach_get("area", area)
    threshold, hair_blue, bust_blue = key(blue, area)
    if bust_blue - hair_blue < MIN_APART:
        fail(f"the mannequin is not blue enough to key: its blueness is {bust_blue:.2f}, the hair's {hair_blue:.2f}, "
             f"less than {MIN_APART} apart")
    score = numpy.clip((threshold - blue) / ((bust_blue - hair_blue) / 2), -1.0, 1.0)
    hair = score > 0
    neighbours = fit_hair.face_neighbours(bust.data)
    for value, least in ((True, fit_hair.SMALLEST_PIECE), (False, fit_hair.LARGEST_HOLE)):
        piece, pieces = fit_hair.pieces(hair == value, neighbours)
        sizes = numpy.bincount(piece[piece >= 0], area[piece >= 0], minlength=pieces)
        total = sizes.sum()
        for small in numpy.flatnonzero(sizes < least * total):
            hair[piece == small] = not value
    if not hair.any() or hair.all():
        fail("the key found no hair, or nothing but hair")
    return score, hair, area, (threshold, hair_blue, bust_blue, float(area[hair].sum() / area.sum()))


def register(bust, hair, template, template_tree):
    """The scale and move that put the mannequin, as the key found it, on the
    template bust."""
    points, _, faces = fit_hair.face_samples(bust, 2, seed=4)
    bald = points[~hair[faces]].reshape(-1, 3)
    rng = numpy.random.default_rng(1)
    if len(bald) > fit_hair.SAMPLES:
        bald = bald[rng.choice(len(bald), fit_hair.SAMPLES, replace=False)]
    height = float(fit_hair.coords(template)[:, 2].max())
    return fit_hair.register_bust(bald, template_tree, height, fit_hair.TEMPLATE_BELOW, 1.0, per_axis=False)


def covering(tree, hair, scale, move):
    """For proto_hair.scalp_cap(): where the bust (its surface [tree], in its
    own space, [scale] and [move] from the body's) shows [hair] from
    outside, in degrees within its edge."""
    from mathutils import Vector

    def covered(directions):
        out = numpy.zeros(len(directions))
        for i, towards in enumerate(directions):
            if proto_hair.angles(towards[None])[1][0] < -65:
                out[i] = -1.0
                continue
            side = numpy.cross(towards, [0.0, 0.0, 1.0] if abs(towards[2]) < 0.9 else [0.0, 1.0, 0.0])
            side /= numpy.linalg.norm(side)
            other = numpy.cross(towards, side)
            spread = numpy.radians(CAP_RAYS)
            found = 0
            for a, b in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
                ray = towards + spread * (a * side + b * other)
                ray /= numpy.linalg.norm(ray)
                start = (proto_hair.CENTRE + ray * 0.6 - move) / scale
                _, _, face, _ = tree.ray_cast(Vector(start), Vector(-ray / scale).normalized(), 10.0)
                found += 1 if face is not None and hair[face] else -1
            out[i] = found / 5 * CAP_RAYS
        return out
    return covered


def as_piece(obj):
    """[obj] (the cut hair) as a Piece: a vertex for every UV it has."""
    mesh = obj.data
    loops = numpy.empty(len(mesh.loops), dtype=numpy.int64)
    mesh.loops.foreach_get("vertex_index", loops)
    uv = numpy.empty(len(loops) * 2)
    mesh.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    normals = numpy.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("normal", normals)
    corners, index = numpy.unique(numpy.column_stack([loops, numpy.rint(uv * 65536)]).astype(numpy.int64), axis=0,
                                  return_inverse=True)
    index = index.ravel()
    uvs = numpy.zeros((len(corners), 2))
    uvs[index] = uv
    faces = [tuple(index[i] for i in polygon.loop_indices) for polygon in mesh.polygons]
    piece = proto_hair.Piece(fit_hair.coords(obj)[corners[:, 0]], faces, uvs, numpy.ones(len(corners)), HAIR,
                             normals.reshape(-1, 3)[corners[:, 0]])
    bpy.data.objects.remove(obj)
    return piece


def export(path, obj):
    """Writes [obj] to the .glb at [path]; returns its triangle count."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True,
        export_yup=True, export_skins=False, export_morph=False, export_animations=False,
        export_materials="EXPORT", export_image_format="NONE", export_vertex_color="ACTIVE",
        export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True)
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def write(out_dir, style, option, lods, materials, extra=None):
    """Writes <id>.glb, its lower [lods] (the objects from LOD0 on) and
    <id>.json: [materials] maps each material's name to (albedo file, shade).
    Returns the LODs' triangle counts."""
    os.makedirs(out_dir, exist_ok=True)
    counts = [export(os.path.join(out_dir, style["id"] + (f"_lod{i}" if i else "") + ".glb"), obj)
              for i, obj in enumerate(lods)]
    data = {"id": style["id"], "name": style["name"], "option": option, "bone": fit_gear.BONES["rigid"],
            "materials": {name: {"albedo": albedo, "shade": round(shade, 4)}
                          for name, (albedo, shade) in materials.items()},
            "triangles": counts[0], "lods": counts}
    data.update(extra or {})
    with open(os.path.join(out_dir, f"{style['id']}.json"), "w") as f:
        f.write(json.dumps(data, indent="\t") + "\n")
    return counts


def main():
    args = parse_args()
    out_dir = os.path.abspath(args.out)
    if out_dir.startswith(os.path.join(fit_hair.REPO, "assets") + os.sep):
        fail("a prototype never goes in assets/")
    if not os.path.exists(args.model):
        fail(f"no model {args.model}")
    if args.style not in proto_hair.style_ids():
        fail(f"no style \"{args.style}\" (expected one of {', '.join(proto_hair.style_ids())})")
    style = dict(proto_hair.load_style(proto_hair.style_path(args.style)), hairline=NATURAL_HAIRLINE)
    template_source = fit_hair.load_styles()["template"]
    bpy.ops.wm.read_homefile(use_empty=True)
    body = fit_hair.Body()
    template = fit_hair.import_lod0(fit_hair.source_path(template_source))
    template.name = "template"
    template_tree = fit_hair.bvh(template)
    to_body = fit_hair.register_template(template, body)

    bust = fit_hair.import_lod0(args.model)
    bust.name = args.style
    image = fit_hair.albedo_pixels(bust)
    if args.stand_in:
        image = painted_blue(image)
    score, hair, area, (threshold, hair_blue, bust_blue, share) = label(bust, image)
    onto = register(bust, hair, template, template_tree)
    scale, move = onto[0] * to_body[0], onto[1] * to_body[0] + to_body[1]
    cap = proto_hair.scalp_cap(style, body, covering(fit_hair.bvh(bust), hair, scale, move),
                               CAP_OCCLUSION)

    fit_hair.cut(bust, fit_hair.split(bust, fit_hair.vertex_scores(bust.data, score, hair, area)))
    image = despilled(image, threshold)
    tone = fit_hair.shade(bust, image)
    body_build.set_coords(bust.data, fit_hair.coords(bust) * scale + move)
    bust.data.update()
    pushed = fit_hair.push_out(bust, body, fit_hair.HAIR_CLEAR)

    os.makedirs(out_dir, exist_ok=True)
    albedo = f"{args.style}_albedo.png"
    rgba = numpy.ones((*image.shape[:2], 4), dtype=numpy.float32)
    rgba[..., :3] = image[::-1]
    body_build.write_png(os.path.join(out_dir, albedo), rgba)
    strands = proto_hair.strand_texture(os.path.join(out_dir, "strands.png"))
    obj = proto_hair.build_object(args.style, [cap, as_piece(bust)])
    triangles = write(out_dir, style, "A", [obj], {proto_hair.STRANDS: ("strands.png", strands),
                                                            HAIR: (albedo, tone)},
                                 {"source": os.path.basename(args.model), "stand_in": args.stand_in,
                                  "key": {"hair": round(hair_blue, 3), "mannequin": round(bust_blue, 3),
                                          "hair_share": round(share, 3)}})[0]
    print(f"{PROG}: {args.style} from {os.path.basename(args.model)}: blueness {hair_blue:.2f} (hair), "
          f"{bust_blue:.2f} (mannequin); {share * 100:.0f}% of the bust is hair; {triangles} triangles; pushed out by "
          f"up to {pushed * 1000:.0f} mm")


if __name__ == "__main__":
    main()

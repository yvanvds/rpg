"""Builds the game's procedural hairstyles and beards (docs/design/hair.md;
#203, the beards since #205): each style's clumps and braids from its data file
in tools/blender/hair/ (hair_clumps.py, hair_scalp.py), skinned to the base body
so that long hair moves with it, and written to assets/hair/.

    tools/blender/run.sh tools/blender/build_hair.py [--only ID]... [--all] [--force] [--out DIR] [--styles DIR]

For each style:

1. Sculpt: its clumps and braids over the scalp cap (a beard's: the skin cap,
   hair_scalp.skin_cap(), in the beard's own frame), at each level of detail
   (hair_clumps.LODS), kept off the body's skin and, over the chest and
   shoulders, off the outermost chest piece in assets/gear/ (hair_clumps.
   Rest): hair lies on a breastplate rather than through it. It prints how
   far LOD0's scalp cap lies off the skin at least (#222; hair_clumps.
   cap_clearance()).
2. Skin: hair above the chin (HEAD_DOWN_TO) is rigid on the head bone; below
   the collar (BODY_FROM) it moves as the skin nearest it does, by that
   skin's weights for the neck, spine and collarbones only (BODY_BONES): an
   arm swinging past it does not take it along, nor does the head, turning,
   take the hair on the back. In between, the one blends into the other.
   The skin it follows is the body's in REST_ZONES, so not the ears or the
   arms. A beard does the same from lower down, with the neck in between
   (#218): rigid on the head down to the mouth (BEARD_HEAD_DOWN_TO), then
   easing onto the neck bone (BEARD_NECK_FROM), which turns half as far as
   the head, and onto the body's skin from the chest (BEARD_BODY_FROM);
   to the side, below the jaw line (jaw_line()), onto the skin sooner. The
   hair on the chin's skin stays on the head (BEARD_HUG; #230).
   Each of a beard's vertices is weighted, and shaped (step 3), as the
   point on its clump's unbent line would be (hair_clumps.Clump.anchors()):
   a curl moves as one. A beard's braid hangs (#225; hair_clumps.
   hanging()): it stays on the neck bone where it would go onto the body,
   so it follows the chin round rather than swinging out diagonally.
3. Shapes: every body shape that moves it, each vertex as the skin nearest
   it in REST_ZONES moves (hair_body.transfer_shapes()), so it follows the
   head, neck, shoulder and chest sliders and the race shapes. A beard's
   hair slides along the skin with its root, pushed out by the skin under
   it (#225): on the dwarf's short neck it hangs from the chin rather than
   being squashed up from the chin to the chest. The hair
   rides the joints the shapes move (#215): the game keeps the unshaped
   body's skin on it, so skinning carries each vertex by its bones' joint
   offsets (blend_shapes.json, weighted by its skin weights; joint_moves()),
   and a shape keeps only the rest of its move, where that is longer than
   SHAPE_LEAST. The shapes that only move the joints (leg length, foot
   size) drop out, and most of the others shrink to the vertices the
   joints do not carry far enough: the file holds about half the shape
   data it would otherwise. A beard also follows the face's expression
   shapes ("ex_..."; #285), so it moves with the mouth and the jaw.
4. Write: assets/hair/<id>.glb, the levels of detail as the meshes <id>,
   <id>_lod1 and <id>_lod2, each skinned to the base body's rig (the body's
   bones, in its order) and carrying its shapes, stored small
   (glb_quantize.py: the shapes, normals and weights in 16-bit integers,
   KHR_mesh_quantization); its .import file, which tells Godot to make no
   levels of detail of its own (write_import(); #315); and the sidecar
   <id>.json:

       {"id", "name", "kind", "fit": "soft", "rides_joints": true,
        "mesh": "<id>.glb", "albedo": the strand texture, "shade": its mean
        linear luminance, "strands": true, "lods": [<LOD0's triangles>, ...],
        "shapes": <count>, "clumps": <count>, "replaces": [<old ids>]}

   Every style shares the strand texture, assets/hair/hair_strands.png (its
   own asset, "hair_strands"): grey strokes, and in its alpha which strands
   go first where the hair thins out (scenes/characters/
   painterly_hair_strands.gdshader).

Without --only or --all, it builds the styles (and the texture) whose files
are missing or draft in tools/asset_manifest.json; it refuses to overwrite an
approved file without --force (tools/blender/asset_manifest.py). With --out
elsewhere, the manifest is not read and every style named, or every style,
is built there, with the texture. The same data file always gives the same
files.
"""

import argparse
import json
import os
import sys

import bpy
import numpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import asset_manifest  # noqa: E402
import build_base_body as body_build  # noqa: E402
import fit_gear  # noqa: E402
import glb_quantize  # noqa: E402
import hair_body  # noqa: E402
import hair_clumps  # noqa: E402
import hair_scalp  # noqa: E402

PROG = "build_hair.py"
DEFAULT_OUT = os.path.join(hair_body.REPO, "assets", "hair")
STRANDS_ID = "hair_strands"
STRANDS_FILE = f"{STRANDS_ID}.png"
# The bones hair follows: the head, and below the chin the neck, the spine
# and the collarbones (the base body's rig).
HEAD_BONE = "head"
BODY_BONES = ("neck_01", "spine_03", "spine_02", "spine_01", "clavicle_l", "clavicle_r")
HAIR_BONES = (HEAD_BONE,) + BODY_BONES
# The bone a vertex follows when the skin nearest it is weighted to none of
# BODY_BONES.
FALLBACK_BONE = "spine_03"
# Hair is rigid on the head down to this height (metres, the neutral body's:
# its chin) and follows the body from this one (its collar) down.
HEAD_DOWN_TO = 1.64
BODY_FROM = 1.49
# A beard's (#205, #218): rigid on the head down to the mouth, then
# easing onto the neck bone, which turns half as far as the head
# (tools/render_hair.gd's turn_head), and onto the body's skin from the
# chest. Followed by the skin nearest it all the way down, a long beard
# folded where the chin's weight met the chest's as the head turned (#205);
# going from the head straight to the chest, its lower half swung sideways
# and its braids far out (#218). Rigid on the head down to under the chin
# (1.56, 1.48 and 1.32 before #230), the side of a long beard swung out
# over the collar with the jaw and dipped behind a chest piece's collar on
# the dwarf, whose neck is short: it now eases onto the neck from higher
# up, and onto the body sooner.
BEARD_HEAD_DOWN_TO = 1.60
BEARD_NECK_FROM = 1.52
BEARD_BODY_FROM = 1.40
NECK_BONE = "neck_01"
# What keeps a beard on the head above BEARD_NECK_FROM all the same (#230):
# above BEARD_FACE_FROM, the mouth, the face is the head's (a moustache's
# ends, whose anchors lie lower, too); and hair within BEARD_HUG (metres) of
# the skin the head carries follows the head as that skin does, so the chin
# does not turn out through the hair on it. Under BEARD_FACE_FROM the face's
# hold eases off over BEARD_FACE_EASE (metres).
BEARD_FACE_FROM = 1.60
BEARD_FACE_EASE = 0.005
BEARD_HUG = 0.02
# The jaw line (#230; jaw_line()): in slices JAW_SLICE wide (metres) across
# the front of the head (in front of JAW_FRONT, Blender's y), the lowest
# skin the head carries by at least JAW_WEIGHT. It rises from the chin to
# the ears; a beard goes onto the body that much higher to the side
# (hair_weights()).
JAW_WEIGHT = 0.5
JAW_FRONT = 0.02
JAW_SLICE = 0.01
JAW_WIDE = 0.1
# The skin hair follows and takes its shapes from.
REST_ZONES = ("head", "face", "neck", "torso", "shoulders", "hips")
# The shape of hair on a head that is larger for its body than the base body's (a gnome's, #384;
# large_head()): the game scales the Head bone, and what hangs from the head on the bones under it
# would stay as it is, so that a gnome's chin came through its beard. The shape is for a head this many
# times as large, and the game (CharacterAppearance.LARGE_HEAD) gives it the part of that which a
# race's head has. A beard grows with the head all the way down; a hairstyle down to the first of these heights
# (metres), and from the second one it lies on the body as it does.
LARGE_HEAD_SHAPE = "head_large"
LARGE_HEAD = 1.5
LARGE_HEAD_DOWN_TO = 1.54
LARGE_HEAD_BODY_FROM = 1.40
# Smoothing passes over the body's weights under the hair, so a clump whose
# nearest skin turns from the shoulder to the back doesn't jump.
WEIGHT_SMOOTHING = 6
# Smoothing passes over each shape's moves (hair_body.transfer_shapes()), and
# the shortest move (metres) a shape keeps: the file holds only the vertices a
# shape moves further.
SHAPE_SMOOTHING = 10
SHAPE_LEAST = 0.0002


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--out", metavar="DIR", default=DEFAULT_OUT,
                        help="where to write the styles (default: %(default)s); elsewhere, the manifest is not read "
                             "and every style named, or every style, is built")
    parser.add_argument("--styles", metavar="DIR", default=hair_scalp.STYLES_DIR,
                        help="the styles' data files (default: %(default)s)")
    asset_manifest.add_arguments(parser)
    return parser.parse_args(argv)


def fail(message):
    sys.exit(f"{PROG}: {message}")


def style_files(style_id, out_dir):
    return [os.path.join(out_dir, f"{style_id}.glb"), os.path.join(out_dir, f"{style_id}.json")]


# --- Skin --------------------------------------------------------------------------


def head_share(heights, top=HEAD_DOWN_TO, bottom=BODY_FROM):
    """How much each vertex at [heights] follows the head rather than the
    body: 1 down to [top], 0 from [bottom], eased between."""
    t = numpy.clip((heights - bottom) / (top - bottom), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def hair_weights(obj, body, surface, table, beard=False, anchors=None, hang=None):
    """Each vertex's weight (n, len(HAIR_BONES)) for HAIR_BONES: the head's
    over the chin; below, that of the skin nearest it ([surface], from the
    body's weights [table]), limited to BODY_BONES and smoothed over the
    piece; at most fit_gear.MAX_INFLUENCES bones, normalised. A [beard]
    does the same from lower down (head_share(), BEARD_HEAD_DOWN_TO,
    BEARD_NECK_FROM and BEARD_BODY_FROM; #205, #218): the face is the
    head's alone, under it the head eases into the neck bone (NECK_BONE),
    and that into the body, which a long beard's tip on the chest follows,
    so that a long beard bends, rather than folds or swings out, when the
    head turns. With [anchors] (hair_scalp.Piece), each vertex is weighted
    as its anchor would be: a curl turns as one. A beard's vertex with a
    [hang] (hair_scalp.Piece: a braid's, #225) stays on the neck bone by
    that share where it would go onto the body: a braid hangs from the
    chin, rather than its end staying on the chest as its top turns with
    the head. A beard's face (above BEARD_FACE_FROM) and the hair on the
    skin the head carries (within BEARD_HUG) stay on the head; to the side,
    below the jaw line (jaw_line()), it goes onto the body as much higher
    as the jaw line is there than under the chin (#230)."""
    co = hair_body.coords(obj) if anchors is None else anchors
    corners, weights, location, _ = surface.nearest(co)
    under = (table[corners] * weights[:, :, None]).sum(axis=1)
    on_head_skin = under[:, HAIR_BONES.index(HEAD_BONE)].copy()
    # The head's share is the height's alone (head_share()): the skin
    # under a clump's top is the head's, and smoothed down the clump it
    # would carry the head into the hair on the back.
    under[:, HAIR_BONES.index(HEAD_BONE)] = 0.0
    total = under.sum(axis=1, keepdims=True)
    fallback = numpy.zeros(len(HAIR_BONES))
    fallback[HAIR_BONES.index(FALLBACK_BONE)] = 1.0
    under = numpy.where(total > 1e-6, under / numpy.maximum(total, 1e-12), fallback)
    under = hair_body.smooth_over(under, hair_body.edge_array(obj.data), WEIGHT_SMOOTHING)
    head = numpy.zeros(len(HAIR_BONES))
    head[HAIR_BONES.index(HEAD_BONE)] = 1.0
    if beard:
        neck = numpy.zeros(len(HAIR_BONES))
        neck[HAIR_BONES.index(NECK_BONE)] = 1.0
        off_skin = numpy.linalg.norm(co - location, axis=1)
        share = numpy.maximum.reduce([
            head_share(co[:, 2], BEARD_HEAD_DOWN_TO, BEARD_NECK_FROM),
            head_share(hair_body.coords(obj)[:, 2], BEARD_FACE_FROM, BEARD_FACE_FROM - BEARD_FACE_EASE),
            on_head_skin * head_share(-off_skin, 0.0, -BEARD_HUG)])[:, None]
        jaw = jaw_line(body, table)
        on_neck = head_share(co[:, 2] - (jaw(co[:, 0]) - jaw(numpy.zeros(1))), BEARD_NECK_FROM,
                             BEARD_BODY_FROM)[:, None]
        if hang is not None:
            on_neck = numpy.maximum(on_neck, hang[:, None])
        return strongest(head * share + (neck * on_neck + under * (1 - on_neck)) * (1 - share))
    share = head_share(co[:, 2])[:, None]
    return strongest(head * share + under * (1 - share))


def jaw_line(body, table):
    """The jaw line of [body] (#230): a function of x (n,) that gives the
    height (n,) of the lowest skin in front that the head carries (by
    [table], body.weights(HAIR_BONES)) that far to the side, never lower
    further out (JAW_WEIGHT, JAW_FRONT, JAW_SLICE, JAW_WIDE)."""
    on_head = table[:, HAIR_BONES.index(HEAD_BONE)] >= JAW_WEIGHT
    front = body.co[:, 1] < JAW_FRONT
    across = numpy.abs(body.co[:, 0])
    middles = numpy.arange(0.0, JAW_WIDE + JAW_SLICE / 2, JAW_SLICE)
    lows = numpy.array([body.co[on_head & front & (numpy.abs(across - x) <= JAW_SLICE / 2), 2].min(initial=numpy.inf)
                        for x in middles])
    found = numpy.isfinite(lows)
    middles, lows = middles[found], numpy.maximum.accumulate(lows[found])
    return lambda x: numpy.interp(numpy.abs(x), middles, lows)


def strongest(mixed):
    """The strongest fit_gear.MAX_INFLUENCES of each row of weights
    [mixed], normalised."""
    weakest = numpy.argsort(mixed, axis=1)[:, :max(len(HAIR_BONES) - fit_gear.MAX_INFLUENCES, 0)]
    numpy.put_along_axis(mixed, weakest, 0.0, axis=1)
    mixed[mixed < 0.001] = 0.0
    return mixed / mixed.sum(axis=1, keepdims=True)


def skin(obj, body, weights):
    """Parents [obj] to the body's armature with [weights] (hair_weights()),
    its vertex groups those of the body, in the body's order."""
    for group in body.mesh.vertex_groups:
        obj.vertex_groups.new(name=group.name)
    for column, bone in enumerate(HAIR_BONES):
        group = obj.vertex_groups[bone]
        for vertex in numpy.flatnonzero(weights[:, column] > 0.0):
            group.add([int(vertex)], float(weights[vertex, column]), "REPLACE")
    obj.parent = body.armature
    deform = obj.modifiers.new("Armature", "ARMATURE")
    deform.object = body.armature


def large_head(obj, body, weights, beard):
    """Adds the shape LARGE_HEAD_SHAPE to [obj], skinned by [weights] (hair_weights()): how far
    each vertex has to move so that it is as much further from the head joint as one on a
    head LARGE_HEAD times as large, once the scaled Head bone has carried its share."""
    joint = numpy.array(body.armature.data.bones[HEAD_BONE].head_local)
    co = hair_body.coords(obj)
    carried = 1.0 + weights[:, HAIR_BONES.index(HEAD_BONE)] * (LARGE_HEAD - 1.0)
    share = numpy.ones(len(co)) if beard else head_share(co[:, 2], LARGE_HEAD_DOWN_TO, LARGE_HEAD_BODY_FROM)
    moved = co + (co - joint) * ((LARGE_HEAD / carried - 1.0) * share)[:, None]
    if obj.data.shape_keys is None:
        obj.shape_key_add(name="Basis", from_mix=False)
    key = obj.shape_key_add(name=LARGE_HEAD_SHAPE, from_mix=False)
    key.data.foreach_set("co", moved.astype(numpy.float32).ravel())


def joint_offsets():
    """Each body shape's joint offsets for HAIR_BONES, as the game reads
    them (blend_shapes.json, in Blender's axes): shape name -> an
    (len(HAIR_BONES), 3) array, a bone the manifest leaves out at zero."""
    with open(fit_gear.MANIFEST_JSON) as f:
        manifest = json.load(f)["shapes"]
    offsets = {}
    for name, entry in manifest.items():
        rows = numpy.zeros((len(HAIR_BONES), 3))
        for column, bone in enumerate(HAIR_BONES):
            x, y, z = entry.get("bones", {}).get(bone, (0.0, 0.0, 0.0))
            # The manifest is in glTF's axes (Y up, +Z front); Blender's are
            # Z up, -Y front.
            rows[column] = (x, -z, y)
        if rows.any():
            offsets[name] = rows
    return offsets


def joint_moves(weights, offsets):
    """How far skinning with [weights] (hair_weights()) carries each vertex
    at each shape whose joints move ([offsets], joint_offsets()), when the
    hair keeps the unshaped body's skin and the game moves the joints: each
    bone's joint offset, weighted. Exact on a vertex one bone carries; on
    one several bones share, it is exact while they turn alike (as in the
    body's own rest pose, which the hair is sculpted in), and within a few
    millimetres in the game's poses (#215): shape name -> an (n, 3)
    array."""
    return {name: weights @ rows for name, rows in offsets.items()}


# --- Writing -------------------------------------------------------------------------


def export(path, lods, armature):
    """Writes the [lods] (mesh objects skinned to [armature]) to the .glb at
    [path]: skins, shapes (positions only: the hair's normals lean out of the
    whole head of hair, and a shape must not straighten them), UVs and the
    vertex colour, quantized (glb_quantize.quantize()). Returns each level's
    triangle count."""
    bpy.ops.object.select_all(action="DESELECT")
    for obj in lods:
        obj.select_set(True)
    armature.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=False,
        export_skins=True, export_influence_nb=fit_gear.MAX_INFLUENCES, export_morph=True,
        export_morph_normal=False, export_morph_tangent=False, export_morph_animation=False,
        export_try_sparse_sk=True, export_animations=False, export_materials="EXPORT", export_image_format="NONE",
        export_vertex_color="ACTIVE", export_all_vertex_colors=False,
        export_active_vertex_color_when_no_material=True, export_tangents=False, export_extras=False)
    body_build.fill_sparse_byte_offsets(path)
    glb_quantize.quantize(path)
    return [sum(len(p.vertices) - 2 for p in obj.data.polygons) for obj in lods]


def write_import(path):
    """Tells Godot to make no levels of detail of its own from the .glb at
    [path], which brings its three (#315; Godot's default is to thin each out
    further): sets that in its .import file, made if missing, and keeps the
    rest. Godot fills in what is not there when it imports the file."""
    target = path + ".import"
    lines = ["[remap]", "", 'importer="scene"', 'type="PackedScene"', "", "[params]", "",
             "gltf/texture_map_mode=1"]  # What Godot gives a file that is new to it; left out, it takes 0.
    if os.path.exists(target):
        with open(target) as f:
            lines = f.read().splitlines()
    key = "meshes/generate_lods="
    setting = key + "false"
    if any(line.startswith(key) for line in lines):
        lines = [setting if line.startswith(key) else line for line in lines]
    else:
        lines.insert(lines.index("[params]") + 2, setting)
    with open(target, "w") as f:
        f.write("\n".join(lines) + "\n")


def texture_reference(out_dir):
    """The strand texture as a sidecar names it: its res:// path in the repo,
    its file name elsewhere."""
    path = os.path.join(out_dir, STRANDS_FILE)
    inside = os.path.abspath(path).startswith(hair_body.REPO + os.sep)
    return asset_manifest.res_path(path) if inside else STRANDS_FILE


def build(style, out_dir, shade):
    bpy.ops.wm.read_homefile(use_empty=True)
    beard = style.get("kind", "hair") == "beard"
    body = hair_body.Body(expressions=beard)
    rest = hair_clumps.Rest(body, hair_body.chest_trees(), hair_scalp.frame_of(style, body))
    lods, clumps, anchors, clear = hair_clumps.sculpt(style, rest)
    surface = body.surface(REST_ZONES)
    table = body.weights(list(HAIR_BONES))
    offsets = joint_offsets()
    shapes = None
    for obj, anchored in zip(lods, anchors):
        # A beard's curls hang off the face, over skin that the shapes
        # move unlike (the chin, the neck, the chest): each of its
        # vertices moves as its anchor does (#218). A hairstyle's lie on
        # the head.
        weights = hair_weights(obj, body, surface, table, beard, *((anchored["anchors"], anchored["hang"]) if beard
                                                                   else (None, None)))
        roots = anchored["roots"] if beard else None
        anchored = anchored["anchors"] if beard else None
        kept = hair_body.transfer_shapes(obj, body, surface, SHAPE_SMOOTHING, SHAPE_LEAST,
                                         carried=joint_moves(weights, offsets), anchors=anchored, roots=roots)
        shapes = kept if shapes is None else shapes
        large_head(obj, body, weights, beard)
        skin(obj, body, weights)
    glb, sidecar = style_files(style["id"], out_dir)
    triangles = export(glb, lods, body.armature)
    write_import(glb)
    data = {
        "_comment": f"Generated by tools/blender/{PROG} from tools/blender/hair/{style['id']}.json; do not edit.",
        "id": style["id"], "name": style["name"], "kind": style.get("kind", "hair"), "fit": "soft",
        "rides_joints": True, "mesh": os.path.basename(glb), "albedo": texture_reference(out_dir), "shade": round(shade, 4),
        "strands": True, "lods": triangles, "shapes": len(shapes) + 1, "clumps": clumps,
        "replaces": style.get("replaces", []),
    }
    with open(sidecar, "w") as f:
        f.write(json.dumps(data, indent="\t") + "\n")
    print(f"{PROG}: {style['id']}: {clumps} clumps, {len(hair_clumps.braid_specs(style))} braids, "
          f"{'/'.join(map(str, triangles))} triangles, {len(shapes)} of {len(fit_gear.shape_names(body.mesh))} "
          "body shapes" + ("" if clear is None else f", its cap {clear * 1000:.2f} mm off the skin"))


def main():
    args = parse_args()
    out_dir = os.path.abspath(args.out)
    known = sorted(name[:-5] for name in os.listdir(args.styles) if name.endswith(".json"))
    manifest = asset_manifest.Manifest() if out_dir == DEFAULT_OUT else None
    tool = asset_manifest.tool_path(__file__)
    texture = os.path.join(out_dir, STRANDS_FILE)
    if manifest is not None:
        owned = {sid: [asset_manifest.res_path(f) for f in style_files(sid, out_dir)] for sid in known}
        owned[STRANDS_ID] = [asset_manifest.res_path(texture)]
        chosen = manifest.select(PROG, owned, args)
    else:
        for sid in args.only:
            if sid not in known and sid != STRANDS_ID:
                fail(f"no style \"{sid}\" in {args.styles} (expected one of {', '.join(known)})")
        chosen = [sid for sid in known if sid in args.only or not args.only] + [STRANDS_ID]
    styles = [hair_scalp.load_style(os.path.join(args.styles, f"{sid}.json")) for sid in chosen if sid != STRANDS_ID]
    os.makedirs(out_dir, exist_ok=True)
    # Every style needs the texture: it is written when it was chosen, or
    # when it is missing.
    write_texture = STRANDS_ID in chosen or (styles and not os.path.exists(texture))
    shade = hair_scalp.strand_texture(texture if write_texture else None)
    if write_texture and manifest is not None:
        manifest.record([asset_manifest.res_path(texture)], tool)
    for style in styles:
        build(style, out_dir, shade)
        if manifest is not None:
            manifest.record([asset_manifest.res_path(f) for f in style_files(style["id"], out_dir)], tool)


if __name__ == "__main__":
    main()

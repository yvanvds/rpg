"""Fits a gear piece to the base body (docs/design/gear.md).

    tools/blender/run.sh tools/blender/fit_gear.py [--only ID]... [--all] [--force] [--out DIR] [--src DIR]
    tools/blender/run.sh tools/blender/fit_gear.py --mesh FILE --spec FILE.json [--force] [--out DIR]

A piece is made in two steps. prepare() takes the modelled piece (a mesh
around the neutral base body, in the body's space: 1 unit = 1 m, the feet at
the origin) and its spec (below), turns a weapon to the weapon convention,
unwraps it, bakes its textures, and writes the modelled piece to
assets/gear/src/ (or DIR/src):

- src/<id>.glb: the modelled mesh, with its UVs, not fitted.
- src/<id>.json: its spec, and a weapon's measures (grip, length, handle).
- <id>_albedo.png and <id>_mask.png (in assets/gear/): its textures (below).

fit() then fits that modelled piece to the base body as it is now, and
writes to assets/gear/ (or DIR) the piece's <id>.glb and its sidecar
<id>.json. Only fit() depends on the base body, so after the body changes
every piece is fitted again from src/, without modelling it again and
without touching its textures (docs/design/assets.md):

    tools/blender/run.sh tools/blender/fit_gear.py --all --force

Without --mesh, this script fits again the pieces in src/: those named
with --only, every one with --all, or else only those whose fitted files
are missing or draft in tools/asset_manifest.json. It refuses to overwrite
an approved file without --force (tools/blender/asset_manifest.py). With
--mesh FILE --spec FILE.json, it prepares and fits a piece modelled
elsewhere (a .glb, .gltf or .obj; the first mesh in the file), the way
build_placeholder_gear.py does its own. With --out outside the repo's
assets/gear/, the manifest is not read: every piece named, or every one, is
fitted.

The files:

- <id>.glb: the piece. Soft pieces (slot "chest") are skinned to the base
  body's rig: their skin weights are copied from the body (a Data Transfer
  from the nearest body face), and every body blend shape that moves the
  piece by more than SHAPE_EPSILON is reproduced on it as a shape key of the
  same name, made by binding the piece to the body with Surface Deform and
  evaluating the body at each shape (the race-only shapes included), without
  the small bumps of the skin (calming()). So the
  game drives a piece's shapes with the same weights as the body's. Rigid
  pieces (slot "head") keep the neutral head's space: the game puts them on
  the head bone (by its bind pose), so they follow the head-size bone scale
  and the shapes' head fits (blend_shapes.json).
  Weapons (slot "weapon") are moved and turned to the weapon convention
  by prepare() (normalise_weapon(), so src/<id>.glb is turned already): the grip at the origin, the long axis along glTF's
  +Y from the grip to the tip, and the widest direction across the weapon
  along glTF's ±Z.
- <id>_albedo.png: the painterly colour, baked from the mesh's materials
  with Cycles (their diffuse colour times baked ambient occlusion, through
  the base body's Kuwahara filter and soft colour bands). It is light, so
  the tints multiply it.
- <id>_mask.png: the tint channels, baked from the mesh's material names: R
  where a material is named "primary...", G for "secondary...", B for
  "trim..."; the game multiplies the albedo by the piece's three tints
  through it. A face whose material is none of these takes no tint.
- <id>.json: the metadata (the sidecar): the spec plus what the game needs
  to put the piece on (its kind, its files, for a weapon its grip).

The spec, a JSON object:

    {"id": "leather_jerkin", "name": "Leather jerkin", "slot": "chest",
     "zones": ["torso"],          # body zones it hides (zones.json)
     "hides": ["hair"],           # head pieces: any of hair, ears, face
     "finish": "cloth",           # the game material: cloth or metal
     "tints": {"primary": "#7a5a3a", "secondary": "#4a3324", "trim": "#b08a55"},
     "texture_size": 1024,        # optional, TEXTURE_SIZE by default
     "carry": {"down": 50}}       # weapons, optional: carried pointing
                                  # forwards, this far below the horizontal
                                  # (degrees; GearPiece.carry_down); or
                                  # {"upright": 10}: carried upright like a
                                  # walking staff, its head leaning this far
                                  # forwards (GearPiece.carry_upright)

A weapon carried upright also gets "handle_length" in its sidecar: how far
its handle (the thin run from the grip end) reaches, as the game slides the
hand along it to the height of the bearer's hold.

tools/blender/build_placeholder_gear.py models the placeholder pieces and
prepares and fits them through prepare() and fit_from_src() below. Every setting is in this file or the spec;
nothing comes from a .blend.
"""

import argparse
import json
import math
import os
import sys

import bmesh
import bpy
import numpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_manifest  # noqa: E402
import build_base_body as body_build  # noqa: E402

REPO = body_build.REPO
BODY_GLB = os.path.join(REPO, "assets", "characters", "base_body", "base_body.glb")
ZONES_JSON = os.path.join(REPO, "assets", "characters", "base_body", "zones.json")
MANIFEST_JSON = os.path.join(REPO, "assets", "characters", "base_body", "blend_shapes.json")
DEFAULT_OUT = os.path.join(REPO, "assets", "gear")
# The modelled pieces (prepare()), under the gear directory.
SRC = "src"

SLOTS = {"chest": "soft", "head": "rigid", "weapon": "weapon"}
HIDES = ("hair", "ears", "face")
FINISHES = ("cloth", "metal")
CHANNELS = ("primary", "secondary", "trim")
# What a weapon's "carry" may give, one of them (degrees; the game's
# GearPiece.carry_down and carry_lean).
CARRY = ("down", "upright")
# The bones rigid pieces and weapons go on (MPFB's names; the game maps
# them through the bone map).
BONES = {"rigid": "head", "weapon": "hand_r"}

# Seam vertices closer than this (metres) are merged (load_body()).
SEAM_MERGE = 1e-6
# A soft piece's vertex may move in a shape by no more than SHAPE_LIMIT times
# the most the shape moves the body, plus SHAPE_SLACK (metres); a fit that
# does is broken (a bad Surface Deform bind), and fails.
SHAPE_LIMIT = 1.5
SHAPE_SLACK = 0.005
# Every vertex of a chest or head piece lies within this (metres) of the body.
BODY_REACH = 0.1
# A body shape that moves no vertex of a soft piece by more than this
# (metres) is left off it.
SHAPE_EPSILON = 0.0001
# How far around (metres) a shape's movement is averaged: a piece follows a
# broad chest, and not the small bumps of the skin (#317).
CALM_REACH = 0.018
# Bones a soft piece's vertex may follow, as glTF allows four by default.
MAX_INFLUENCES = 4

# The textures (bake_textures()).
TEXTURE_SIZE = 512
BAKE_SAMPLES = 32
AO_DISTANCE = 0.08
AO_STRENGTH = 0.55
KUWAHARA_RADIUS = 4
GEAR_SATURATION = 1.0

# The weapon convention (normalise_weapon()). The weapon is cut into
# WEAPON_SLICES slices along its long axis. Its grip end is the end whose
# outer GRIP_END_SHARE of the length is the roundest across (a handle is
# round; a blade's tip and an axe's head are flat; a hammer's head is
# bigger). The handle starts at the first slice from that end (past a
# pommel) within HANDLE_WIDTH times the narrowest slice of that half, and
# runs for as long as the weapon stays that thin; the grip is the
# handle's middle, but no more than GRIP_MAX_FROM_END from the handle's
# start, so a long-handled hammer is held near its end. The measures are
# taken on WEAPON_SAMPLES points spread over the surface.
WEAPON_SLICES = 48
WEAPON_SAMPLES = 20000
GRIP_END_SHARE = 0.12
HANDLE_WIDTH = 1.5
GRIP_MAX_FROM_END = 0.11


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog="fit_gear.py")
    parser.add_argument("--mesh", help="a piece modelled elsewhere (.glb, .gltf or .obj), in the body's space, "
                                       "to prepare and fit (with --spec)")
    parser.add_argument("--spec", help="that piece's spec (JSON)")
    parser.add_argument("--out", metavar="DIR", default=DEFAULT_OUT,
                        help="where to write the pieces (default: %(default)s); elsewhere, the manifest is not "
                             "read and every piece named, or every piece, is fitted")
    parser.add_argument("--src", metavar="DIR", help="where the modelled pieces are (default: OUT/src)")
    asset_manifest.add_arguments(parser)
    args = parser.parse_args(argv)
    if (args.mesh is None) != (args.spec is None):
        parser.error("--mesh and --spec go together")
    if args.mesh is not None and (args.only or args.all):
        parser.error("--mesh fits the piece its --spec names; leave out --only and --all")
    return args


def fail(message):
    sys.exit(f"fit_gear.py: {message}")


# --- The body -----------------------------------------------------------------


def zone_names():
    with open(ZONES_JSON) as f:
        return json.load(f)["zones"]


def zone_levels():
    with open(ZONES_JSON) as f:
        return json.load(f)["levels"]


def load_body(expressions=False):
    """Imports the base body (assets/characters/base_body/base_body.glb) and
    returns its armature and its Body mesh, at the neutral shape (the
    importer sets every shape key to 1); the other parts are removed. The
    vertices the file splits along UV seams are merged again, so the body is
    one closed surface for Surface Deform and for the shells grown from it.
    What is worn gets the sliders' shapes only and has no use for the eyes'
    bones: the expression shapes (#285) stay with [expressions] (a beard
    follows them), the bones never."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=BODY_GLB)
    imported = set(bpy.data.objects) - before
    armature = next((o for o in imported if o.type == "ARMATURE"), None)
    body = next((o for o in imported if o.name.startswith("Body")), None)
    if armature is None or body is None:
        fail(f"{BODY_GLB} has no armature or no Body mesh")
    for obj in imported - {armature, body}:
        bpy.data.objects.remove(obj)
    armature.name = "Armature"
    body.name = "Body"
    work = bmesh.new()
    work.from_mesh(body.data)
    bmesh.ops.remove_doubles(work, verts=work.verts, dist=SEAM_MERGE)
    work.to_mesh(body.data)
    work.free()
    body.data.update()
    for key in list(body.data.shape_keys.key_blocks):
        if key.name.startswith(body_build.EXPRESSION_PREFIX) and not expressions:
            body.shape_key_remove(key)
        else:
            key.value = 0.0
    bpy.context.view_layer.objects.active = armature
    bpy.ops.object.mode_set(mode="EDIT")
    for name in body_build.EYE_BONES:
        bone = armature.data.edit_bones.get(name)
        if bone is not None:
            armature.data.edit_bones.remove(bone)
    bpy.ops.object.mode_set(mode="OBJECT")
    return armature, body


def body_vertex_zones(body):
    """Each body vertex's zone index, from its vertex colour's alpha."""
    attribute = body.data.color_attributes["Color"]
    levels = zone_levels()
    alpha = numpy.empty(len(attribute.data) * 4, dtype=numpy.float32)
    attribute.data.foreach_get("color", alpha)
    alpha = alpha.reshape(-1, 4)[:, 3]
    if attribute.domain == "CORNER":
        per_vertex = numpy.ones(len(body.data.vertices), dtype=numpy.float32)
        loops = numpy.empty(len(body.data.loops), dtype=numpy.int64)
        body.data.loops.foreach_get("vertex_index", loops)
        per_vertex[loops] = alpha
        alpha = per_vertex
    return numpy.floor(alpha * levels + 1e-4).astype(numpy.int64)


def shape_names(body):
    return [key.name for key in body.data.shape_keys.key_blocks[1:]]


# --- Skin and shapes ------------------------------------------------------------


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def skin_to_body(piece, armature, body):
    """Parents [piece] to the armature with the body's skin weights."""
    for group in body.vertex_groups:
        if group.name not in piece.vertex_groups:
            piece.vertex_groups.new(name=group.name)
    activate(piece)
    transfer = piece.modifiers.new("weights", "DATA_TRANSFER")
    transfer.object = body
    transfer.use_vert_data = True
    transfer.data_types_verts = {"VGROUP_WEIGHTS"}
    transfer.vert_mapping = "POLYINTERP_NEAREST"
    transfer.layers_vgroup_select_src = "ALL"
    transfer.layers_vgroup_select_dst = "NAME"
    with bpy.context.temp_override(object=piece, active_object=piece):
        bpy.ops.object.modifier_apply(modifier=transfer.name)
        bpy.ops.object.vertex_group_clean(group_select_mode="ALL", limit=0.001)
        bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=MAX_INFLUENCES)
        bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    piece.parent = armature
    deform = piece.modifiers.new("Armature", "ARMATURE")
    deform.object = armature


def calming(mesh):
    """What calms a movement of [mesh]'s vertices (a vector each) when it is
    multiplied with it: every vertex then moves as those within about
    CALM_REACH of it do, on either side of the piece, so its lining stays
    under it."""
    points = numpy.empty(len(mesh.vertices) * 3, dtype=numpy.float32)
    mesh.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    normals = numpy.empty(len(mesh.vertices) * 3, dtype=numpy.float32)
    mesh.vertices.foreach_get("normal", normals)
    normals = normals.reshape(-1, 3)
    squares = (points ** 2).sum(axis=1)
    apart = squares[:, None] + squares[None, :] - 2.0 * points @ points.T
    # The arm by the chest is near it too, and does not lie as it does.
    weights = numpy.exp(-0.5 * numpy.maximum(apart, 0.0) / CALM_REACH ** 2) * numpy.abs(normals @ normals.T)
    return weights / weights.sum(axis=1, keepdims=True)


def add_body_shapes(piece, body):
    """Reproduces every body blend shape that moves [piece] as a shape key
    on it, through a Surface Deform bound to the neutral body, and calming().
    Returns the names of the shapes kept."""
    keys = body.data.shape_keys.key_blocks
    for key in keys:
        key.value = 0.0
    for modifier in body.modifiers:
        modifier.show_viewport = False
    activate(piece)
    deform = piece.modifiers.new("fit", "SURFACE_DEFORM")
    deform.target = body
    deform.falloff = 4.0
    piece.modifiers.move(len(piece.modifiers) - 1, 0)
    for modifier in piece.modifiers:
        if modifier != deform:
            modifier.show_viewport = False
    with bpy.context.temp_override(object=piece, active_object=piece):
        bpy.ops.object.surfacedeform_bind(modifier=deform.name)
    if not deform.is_bound:
        fail(f"{piece.name}: Surface Deform could not bind to the body")

    base = body_build.coords(piece.data)
    body_base = body_build.coords(body.data)
    calm = calming(piece.data)
    shapes = {}
    for key in keys[1:]:
        key.value = 1.0
        bpy.context.view_layer.update()
        evaluated = piece.evaluated_get(bpy.context.evaluated_depsgraph_get())
        shaped = body_build.coords(evaluated.data)
        key.value = 0.0
        moved = numpy.linalg.norm(shaped - base, axis=1).max()
        body_shaped = numpy.empty(body_base.size, dtype=numpy.float64)
        key.data.foreach_get("co", body_shaped)
        limit = numpy.linalg.norm(body_shaped.reshape(-1, 3) - body_base, axis=1).max() * SHAPE_LIMIT + SHAPE_SLACK
        if moved > limit:
            fail(f"{piece.name}: body shape {key.name} moves the piece by {moved * 1000:.0f} mm, more than "
                 f"the body ({limit * 1000:.0f} mm allowed): the Surface Deform bind is broken")
        if moved > SHAPE_EPSILON:
            shapes[key.name] = base + calm @ (shaped - base)
    bpy.context.view_layer.update()
    piece.modifiers.remove(deform)
    for modifier in piece.modifiers:
        modifier.show_viewport = True
    for modifier in body.modifiers:
        modifier.show_viewport = True

    piece.shape_key_add(name="Basis", from_mix=False)
    for name, shaped in shapes.items():
        key = piece.shape_key_add(name=name, from_mix=False)
        key.data.foreach_set("co", shaped.astype(numpy.float32).ravel())
    piece.data.shape_keys.use_relative = True
    return list(shapes)


def check_reach(piece, body):
    """Fails when a vertex of [piece] lies further than BODY_REACH from the
    body: a piece modelled around the body stays near it."""
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    for vertex in piece.data.vertices:
        if tree.find_nearest(vertex.co, BODY_REACH)[0] is None:
            fail(f"{piece.name}: vertex {vertex.index} at {tuple(round(v, 3) for v in vertex.co)} lies more than "
                 f"{BODY_REACH * 100:.0f} cm from the body")


def head_clearance(piece, armature, body, hidden_zones):
    """For a rigid head piece: how far each body shape still pushes the
    visible body under the piece (within 4 cm of it, outside
    [hidden_zones]) outwards, along its normals, once the piece follows the
    shape's head fit (blend_shapes.json's "head": a scale about the head
    joint and an offset), in mm, largest first."""
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromObject(piece, bpy.context.evaluated_depsgraph_get())
    base = body_build.coords(body.data)
    normals = numpy.empty(len(base) * 3, dtype=numpy.float64)
    body.data.vertices.foreach_get("normal", normals)
    normals = normals.reshape(-1, 3)
    names = zone_names()
    shown = ~numpy.isin(body_vertex_zones(body), [names.index(zone) for zone in hidden_zones])
    near = shown & numpy.array([tree.find_nearest(tuple(point), 0.04)[0] is not None for point in base])
    joint = numpy.array(armature.data.bones["head"].head_local)
    with open(MANIFEST_JSON) as f:
        manifest = json.load(f)["shapes"]

    def blender(values):
        # The manifest is in glTF's axes (Y up, +Z front); Blender's are Z up, -Y front.
        return numpy.array([values[0], -values[2], values[1]])

    pushed = []
    for key in body.data.shape_keys.key_blocks[1:]:
        shaped = numpy.empty(len(base) * 3, dtype=numpy.float64)
        key.data.foreach_get("co", shaped)
        entry = manifest.get(key.name, {})
        fit_ = entry.get("head", {"scale": 0.0, "offset": [0.0, 0.0, 0.0]})
        follows = blender(entry.get("bones", {}).get("head", [0.0, 0.0, 0.0])) \
            + fit_["scale"] * (base[near] - joint) + blender(fit_["offset"])
        residual = shaped.reshape(-1, 3)[near] - base[near] - follows
        outward = (residual * normals[near]).sum(axis=1)
        pushed.append((float(outward.max()) * 1000.0 if len(outward) else 0.0, key.name))
    return sorted(pushed, reverse=True)


# --- Weapons ------------------------------------------------------------------------


def surface_samples(mesh, count):
    """[count] points spread over [mesh]'s surface by area (a fixed seed,
    so a rerun agrees): a low-poly handle has vertices only at its ends."""
    mesh.calc_loop_triangles()
    corners = numpy.empty(len(mesh.loop_triangles) * 3, dtype=numpy.int64)
    mesh.loop_triangles.foreach_get("vertices", corners)
    triangles = body_build.coords(mesh)[corners.reshape(-1, 3)]
    areas = numpy.linalg.norm(numpy.cross(triangles[:, 1] - triangles[:, 0], triangles[:, 2] - triangles[:, 0]), axis=1)
    rng = numpy.random.default_rng(0)
    picks = rng.choice(len(triangles), size=count, p=areas / areas.sum())
    a, b = rng.random(count), rng.random(count)
    flip = a + b > 1.0
    a[flip], b[flip] = 1.0 - a[flip], 1.0 - b[flip]
    chosen = triangles[picks]
    return chosen[:, 0] + (chosen[:, 1] - chosen[:, 0]) * a[:, None] + (chosen[:, 2] - chosen[:, 0]) * b[:, None]


def normalise_weapon(piece):
    """Moves and turns [piece] to the weapon convention: the grip at the
    origin, the long axis along Blender's +Z (glTF's +Y) from the grip to
    the tip, the widest direction across it along Blender's -Y (glTF's +Z).
    Returns the grip's distance from the grip end, the weapon's length and
    the handle's length from the grip end."""
    mesh = piece.data
    points = surface_samples(mesh, WEAPON_SAMPLES)
    centre = points.mean(axis=0)
    values, vectors = numpy.linalg.eigh(numpy.cov((points - centre).T))
    axes = vectors[:, numpy.argsort(values)[::-1]].T  # long, wide, narrow
    along = (points - centre) @ axes[0]
    low, high = along.min(), along.max()
    length = high - low
    bins = numpy.clip(((along - low) / length * WEAPON_SLICES).astype(int), 0, WEAPON_SLICES - 1)
    width = numpy.zeros(WEAPON_SLICES)
    roundness = numpy.zeros(WEAPON_SLICES)
    for i in range(WEAPON_SLICES):
        inside = points[bins == i] - centre
        if len(inside) < 3:
            continue
        extents = [float(numpy.ptp(inside @ axes[k])) for k in (1, 2)]
        width[i] = max(extents)
        roundness[i] = min(extents) / max(max(extents), 1e-6)
    end = max(1, int(round(WEAPON_SLICES * GRIP_END_SHARE)))
    ends = [(roundness[:end].mean(), -width[:end].mean(), 1.0), (roundness[-end:].mean(), -width[-end:].mean(), -1.0)]
    # The grip end is the roundest; between equally round ends, the thinner.
    grip_side = max(ends)[2]
    if grip_side < 0:
        axes[0] = -axes[0]
        along = -along
        low, high = -high, -low
        width = width[::-1]
    # The handle: from the first thin slice near the grip end (past a
    # pommel) for as long as the weapon stays thin.
    near_end = width[:WEAPON_SLICES // 2]
    narrowest = near_end[near_end > 0].min()
    thin = (width > 0) & (width <= narrowest * HANDLE_WIDTH)
    start = int(numpy.argmax(thin[:WEAPON_SLICES // 4])) if thin[:WEAPON_SLICES // 4].any() else 0
    stop = start
    while stop < WEAPON_SLICES and thin[stop]:
        stop += 1
    slice_length = length / WEAPON_SLICES
    grip_from_end = start * slice_length + min((stop - start) * slice_length / 2.0, GRIP_MAX_FROM_END)
    grip = centre + axes[0] * (low + grip_from_end)

    points = body_build.coords(mesh)
    along = (points - centre) @ axes[0]
    # The wide axis' sign: towards the side with more of the weapon's head
    # (the far half), so the convention is the same on every run.
    far = along > (low + high) / 2.0
    if ((points[far] - grip) @ axes[1]).sum() < 0.0:
        axes[1] = -axes[1]
    # Rows: where each Blender axis of the result points in the old space.
    long_axis, wide_axis = axes[0], axes[1]
    x_axis = numpy.cross(-wide_axis, long_axis)
    rotation = numpy.array([x_axis, -wide_axis, long_axis])
    local = (points - grip) @ rotation.T
    piece.matrix_world = piece.matrix_world.Identity(4)
    body_build.set_coords(mesh, local)
    return grip_from_end, length, stop * slice_length


# --- Textures -----------------------------------------------------------------------


def channel_of(material):
    name = material.name.lower() if material else ""
    for index, channel in enumerate(CHANNELS):
        if name.startswith(channel):
            return index
    return -1


def ensure_uvs(piece):
    if piece.data.uv_layers:
        return
    activate(piece)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake_pass(piece, image, kind, materials):
    """Bakes [kind] into [image] with [materials] on the piece's slots."""
    originals = [slot.material for slot in piece.material_slots]
    for slot, material in zip(piece.material_slots, materials):
        slot.material = material
    for material in set(materials):
        nodes = material.node_tree.nodes
        target = nodes.get("bake_target") or nodes.new("ShaderNodeTexImage")
        target.name = "bake_target"
        target.image = image
        nodes.active = target
    activate(piece)
    settings = {"type": kind, "use_clear": True,
                # Past its islands a bake goes on as at their edges, over the whole texture: else a narrow gap
                # between two of them shows as a black slit.
                "margin": image.size[0], "margin_type": "EXTEND"}
    if kind == "DIFFUSE":
        settings["pass_filter"] = {"COLOR"}
    bpy.ops.object.bake(**settings)
    for material in set(materials):
        material.node_tree.nodes.remove(material.node_tree.nodes["bake_target"])
    for slot, material in zip(piece.material_slots, originals):
        slot.material = material


def node_material(name):
    """A new material with a node tree (always there from Blender 5)."""
    material = bpy.data.materials.new(name)
    if bpy.app.version < (5, 0, 0):
        material.use_nodes = True
    return material


def emission_material(name, colour):
    material = node_material(name)
    nodes = material.node_tree.nodes
    nodes.clear()
    emission = nodes.new("ShaderNodeEmission")
    emission.inputs["Color"].default_value = (*colour, 1.0)
    output = nodes.new("ShaderNodeOutputMaterial")
    material.node_tree.links.new(emission.outputs[0], output.inputs[0])
    return material


def image_pixels(image):
    """A baked image as a float array [rows from the top, columns, RGBA]."""
    width, height = image.size
    pixels = numpy.empty(width * height * 4, dtype=numpy.float32)
    image.pixels.foreach_get(pixels)
    return pixels.reshape(height, width, 4)[::-1].copy()


def linear_to_srgb(values):
    values = numpy.clip(values, 0.0, 1.0)
    return numpy.where(values <= 0.0031308, values * 12.92, 1.055 * numpy.power(values, 1.0 / 2.4) - 0.055)


def bake_textures(piece, size, out_dir, piece_id):
    """Writes <id>_albedo.png and <id>_mask.png, then gives the piece one
    plain material named after it."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = BAKE_SAMPLES
    scene.cycles.seed = 0
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")
    scene.world.light_settings.distance = AO_DISTANCE
    for obj in scene.objects:
        obj.hide_render = obj != piece

    for slot in piece.material_slots:
        if slot.material is None:
            slot.material = node_material("untinted")
        elif slot.material.node_tree is None:
            slot.material.use_nodes = True
    materials = [slot.material for slot in piece.material_slots]

    def bake(kind, slots):
        image = bpy.data.images.new(f"{piece_id}_{kind}", size, size, alpha=False, float_buffer=True)
        bake_pass(piece, image, kind, slots)
        pixels = image_pixels(image)
        bpy.data.images.remove(image)
        return pixels

    colours = bake("DIFFUSE", materials)
    occlusion = bake("AO", materials)
    masks = {}
    for material in set(materials):
        channel = channel_of(material)
        colour = [1.0 if i == channel else 0.0 for i in range(3)]
        masks[material] = emission_material(f"mask_{material.name}", colour)
    mask = bake("EMIT", [masks[material] for material in materials])

    albedo = colours.copy()
    albedo[..., :3] *= 1.0 - AO_STRENGTH * (1.0 - occlusion[..., :1])
    rgb = body_build.kuwahara(albedo[..., :3], KUWAHARA_RADIUS)
    albedo[..., :3] = body_build.soft_bands(rgb, GEAR_SATURATION)
    albedo[..., :3] = linear_to_srgb(albedo[..., :3])
    albedo[..., 3] = 1.0
    mask[..., :3] = numpy.round(numpy.clip(mask[..., :3], 0.0, 1.0))
    mask[..., 3] = 1.0
    body_build.write_png(os.path.join(out_dir, f"{piece_id}_albedo.png"), albedo)
    body_build.write_png(os.path.join(out_dir, f"{piece_id}_mask.png"), mask)

    piece.data.materials.clear()
    piece.data.materials.append(bpy.data.materials.get(piece_id) or bpy.data.materials.new(piece_id))
    for polygon in piece.data.polygons:
        polygon.material_index = 0


# --- Export ---------------------------------------------------------------------------


def export_piece(path, piece, armature):
    bpy.ops.object.select_all(action="DESELECT")
    piece.select_set(True)
    skinned = armature is not None
    if skinned:
        armature.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_skins=skinned,
        export_influence_nb=MAX_INFLUENCES,
        export_morph=skinned,
        export_morph_normal=True,
        export_morph_tangent=False,
        export_morph_animation=False,
        export_try_sparse_sk=True,
        export_animations=False,
        export_materials="EXPORT",
        export_image_format="NONE",
        export_vertex_color="NONE",
        export_tangents=False,
        export_extras=False,
    )
    body_build.fill_sparse_byte_offsets(path)


def check_spec(spec):
    for field in ("id", "name", "slot"):
        if not isinstance(spec.get(field), str) or not spec[field]:
            fail(f"the spec needs a \"{field}\"")
    if spec["slot"] not in SLOTS:
        fail(f"unknown slot \"{spec['slot']}\" (expected one of {', '.join(SLOTS)})")
    zones = zone_names()
    for zone in spec.get("zones", []):
        if zone not in zones:
            fail(f"unknown body zone \"{zone}\" (expected one of {', '.join(zones)})")
    for hidden in spec.get("hides", []):
        if hidden not in HIDES:
            fail(f"\"hides\" may hold {', '.join(HIDES)}, not \"{hidden}\"")
    if spec.get("hides") and spec["slot"] != "head":
        fail("only a head piece hides hair, ears or face")
    if spec.get("finish", "cloth") not in FINISHES:
        fail(f"unknown finish \"{spec['finish']}\" (expected one of {', '.join(FINISHES)})")
    for channel in spec.get("tints", {}):
        if channel not in CHANNELS:
            fail(f"unknown tint channel \"{channel}\" (expected one of {', '.join(CHANNELS)})")
    if "carry" in spec:
        if spec["slot"] != "weapon" or not isinstance(spec["carry"], dict):
            fail("only a weapon has a \"carry\", an object")
        for key, angle in spec["carry"].items():
            if key not in CARRY or not isinstance(angle, (int, float)) or abs(angle) > 90:
                fail(f"\"carry\" may hold {', '.join(CARRY)}, each an angle from -90 to 90 (degrees)")
        if len(spec["carry"]) != 1:
            fail(f"\"carry\" holds one of {', '.join(CARRY)}")


def write_sidecar(path, spec, extra):
    data = {
        "_comment": "Generated by tools/blender/fit_gear.py; do not edit.",
        "id": spec["id"],
        "name": spec["name"],
        "slot": spec["slot"],
        "kind": SLOTS[spec["slot"]],
        "zones": list(spec.get("zones", [])),
        "hides": list(spec.get("hides", [])),
        "finish": spec.get("finish", "cloth"),
        "tints": {channel: spec.get("tints", {}).get(channel, "#ffffff") for channel in CHANNELS},
        "mesh": f"{spec['id']}.glb",
        "albedo": f"{spec['id']}_albedo.png",
        "mask": f"{spec['id']}_mask.png",
    }
    data.update(extra)
    with open(path, "w") as out:
        out.write(json.dumps(data, indent="\t") + "\n")


def piece_files(piece_id, out_dir, src_dir):
    """The files a piece is made of, as (modelled, fitted): the modelled
    mesh and its spec in [src_dir], and its painted textures, which only
    modelling writes; and the fitted mesh and sidecar, which every fit
    rewrites."""
    modelled = [os.path.join(src_dir, f"{piece_id}.glb"), os.path.join(src_dir, f"{piece_id}.json"),
                os.path.join(out_dir, f"{piece_id}_albedo.png"), os.path.join(out_dir, f"{piece_id}_mask.png")]
    fitted = [os.path.join(out_dir, f"{piece_id}.glb"), os.path.join(out_dir, f"{piece_id}.json")]
    return modelled, fitted


def prepare(piece, spec, out_dir, src_dir):
    """Finishes the modelled [piece] (a mesh object around the neutral body,
    with its channel materials) as [spec] says, before any fitting: a weapon
    is turned to the weapon convention, the piece is unwrapped and its
    textures are baked into [out_dir], and the piece is written to
    [src_dir] as <id>.glb (the mesh, with its UVs) and <id>.json (its spec,
    and a weapon's measures), which is what fit_from_src() fits."""
    check_spec(spec)
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(src_dir, exist_ok=True)
    piece_id = spec["id"]
    activate(piece)
    with bpy.context.temp_override(object=piece, active_object=piece):
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    piece.name = piece.data.name = piece_id
    src = {"_comment": "Generated by tools/blender/fit_gear.py; do not edit. The modelled piece "
                       "(fitted again from here by fit_gear.py).",
           "spec": spec}
    if SLOTS[spec["slot"]] == "weapon":
        grip, length, handle = normalise_weapon(piece)
        src["weapon"] = {"grip_from_end": grip, "length": length, "handle_length": handle}
    ensure_uvs(piece)
    bake_textures(piece, spec.get("texture_size", TEXTURE_SIZE), out_dir, piece_id)
    export_piece(os.path.join(src_dir, f"{piece_id}.glb"), piece, None)
    with open(os.path.join(src_dir, f"{piece_id}.json"), "w") as out:
        out.write(json.dumps(src, indent="\t") + "\n")


def fit_from_src(piece_id, out_dir, src_dir):
    """Fits the piece [piece_id] that prepare() wrote to [src_dir] to the
    base body, in a fresh scene, and writes <id>.glb and <id>.json to
    [out_dir]. Its textures are not touched."""
    with open(os.path.join(src_dir, f"{piece_id}.json")) as f:
        src = json.load(f)
    bpy.ops.wm.read_homefile(use_empty=True)
    armature, body = load_body()
    piece = import_mesh(os.path.join(src_dir, f"{piece_id}.glb"))
    fit(piece, src, armature, body, out_dir)


def fit(piece, src, armature, body, out_dir):
    """Fits [piece] (a piece prepare() wrote, read back) as its [src] says
    and writes its mesh and sidecar to [out_dir]. [armature] and [body] are
    load_body()'s."""
    spec = src["spec"]
    check_spec(spec)
    os.makedirs(out_dir, exist_ok=True)
    kind = SLOTS[spec["slot"]]
    piece_id = spec["id"]
    piece.name = piece.data.name = piece_id
    piece.data.materials.clear()
    piece.data.materials.append(bpy.data.materials.get(piece_id) or bpy.data.materials.new(piece_id))
    extra = {}
    if kind == "weapon":
        measures = src["weapon"]
        extra = {"bone": BONES[kind], "grip_from_end": round(measures["grip_from_end"], 4),
                 "length": round(measures["length"], 4)}
        if "carry" in spec:
            extra["carry"] = {key: spec["carry"][key] for key in CARRY if key in spec["carry"]}
            if "upright" in spec["carry"]:
                extra["handle_length"] = round(measures["handle_length"], 4)
    elif kind == "rigid":
        extra = {"bone": BONES[kind]}
    if kind != "weapon":
        check_reach(piece, body)
    report = ""
    if kind == "soft":
        skin_to_body(piece, armature, body)
        shapes = add_body_shapes(piece, body)
        extra = {"shapes": len(shapes)}
        report = f", {len(shapes)} of {len(shape_names(body))} body shapes"
    elif kind == "rigid":
        hidden = list(spec.get("zones", [])) + [zone for zone in ("ears", "face") if zone in spec.get("hides", [])]
        worst = head_clearance(piece, armature, body, hidden)[:3]
        report = ", the head pushes out under it by " + ", ".join(f"{mm:.1f} mm ({name})" for mm, name in worst)
    export_piece(os.path.join(out_dir, f"{piece_id}.glb"), piece, armature if kind == "soft" else None)
    write_sidecar(os.path.join(out_dir, f"{piece_id}.json"), spec, extra)
    print(f"fit_gear: {piece_id} ({spec['slot']}, {kind}): {len(piece.data.vertices)} vertices{report}")


def import_mesh(path):
    before = set(bpy.data.objects)
    if path.endswith(".obj"):
        bpy.ops.wm.obj_import(filepath=path)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    meshes = [obj for obj in set(bpy.data.objects) - before if obj.type == "MESH"]
    if not meshes:
        fail(f"{path} holds no mesh")
    piece = sorted(meshes, key=lambda obj: obj.name)[0]
    piece.parent = None
    for obj in set(bpy.data.objects) - before - {piece}:
        bpy.data.objects.remove(obj)
    piece.vertex_groups.clear()
    piece.modifiers.clear()
    if piece.data.shape_keys:
        piece.shape_key_clear()
    return piece


def main():
    args = parse_args()
    out_dir = os.path.abspath(args.out)
    src_dir = os.path.abspath(args.src) if args.src else os.path.join(out_dir, SRC)
    manifest = asset_manifest.Manifest() if out_dir == DEFAULT_OUT else None
    tool = asset_manifest.tool_path(__file__)
    if args.mesh is not None:
        # A piece modelled elsewhere: prepared and fitted, like a placeholder.
        with open(args.spec) as f:
            spec = json.load(f)
        check_spec(spec)
        piece_id = spec["id"]
        modelled, fitted = piece_files(piece_id, out_dir, src_dir)
        if manifest is not None:
            args.only = [piece_id]
            owned = {piece_id: [asset_manifest.res_path(f) for f in modelled + fitted]}
            manifest.select("fit_gear.py", owned, args)
        bpy.ops.wm.read_homefile(use_empty=True)
        prepare(import_mesh(os.path.abspath(args.mesh)), spec, out_dir, src_dir)
        fit_from_src(piece_id, out_dir, src_dir)
        if manifest is not None:
            manifest.record([asset_manifest.res_path(f) for f in modelled + fitted], tool)
        return

    # Fit again the pieces modelled before, from what prepare() wrote.
    pieces = sorted(f[:-len(".json")] for f in os.listdir(src_dir) if f.endswith(".json")) \
        if os.path.isdir(src_dir) else []
    if manifest is not None:
        owned = {piece_id: [asset_manifest.res_path(f) for f in piece_files(piece_id, out_dir, src_dir)[1]]
                 for piece_id in pieces}
        build = manifest.select("fit_gear.py", owned, args)
    else:
        for piece_id in args.only:
            if piece_id not in pieces:
                fail(f"no modelled piece \"{piece_id}\" in {src_dir}")
        build = [piece_id for piece_id in pieces if piece_id in args.only or not args.only]
    for piece_id in build:
        fit_from_src(piece_id, out_dir, src_dir)
        if manifest is not None:
            manifest.record([asset_manifest.res_path(f) for f in piece_files(piece_id, out_dir, src_dir)[1]], tool)


if __name__ == "__main__":
    main()

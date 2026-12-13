"""Builds the player's base body (docs/DESIGN.md, "Player character" and
"Art direction").

    tools/blender/run.sh tools/blender/build_base_body.py [--out DIR]

Creates a neutral MPFB human with lightly stylised proportions, on MPFB's
game-engine rig, with low-poly eyes, eyebrows, eyelashes and simple scripted
underwear, and writes to assets/characters/base_body/ (or DIR):

- base_body.glb: the skinned meshes Body, Underwear, Eyes, Eyebrows and
  Eyelashes on the 53-bone rig, at 1 unit = 1 m, facing +Z. It carries no
  textures; Godot gives each surface a painterly material
  (assets/characters/base_body/*.tres, see the .glb.import file). The Body and
  Underwear carry a per-vertex ambient-occlusion term in their vertex colour,
  which the skin shader paints in.
- skin_albedo.png, eyes_albedo.png, eyebrows_albedo.png and
  eyelashes_albedo.png: the stylised textures (see stylise() below).

Every setting is in this file; nothing comes from a .blend, so a rerun writes
the same files. The source assets are MPFB's CC0 base mesh, targets and rig,
and the CC0 MakeHuman system assets pack (eyes, eyebrows, eyelashes, skins);
see docs/DESIGN.md, "Tech choices".
"""

import argparse
import importlib
import math
import os
import struct
import sys
import zlib

import bmesh
import bpy
import numpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DEFAULT_OUT = os.path.join(REPO, "assets", "characters", "base_body")

RIG = "game_engine"

# MPFB's macro sliders, 0..1. A neutral human: gender, age, weight, muscle and
# race mix are MPFB's defaults; height 0.6 makes it about 1.8 m tall.
MACROS = {
    "gender": 0.5,
    "age": 0.5,
    "muscle": 0.5,
    "weight": 0.5,
    "proportions": 0.5,
    "height": 0.6,
    "cupsize": 0.5,
    "firmness": 0.5,
    "race": {"asian": 0.33, "caucasian": 0.33, "african": 0.33},
}

# The light stylisation, as MPFB targets and weights: a slightly larger head
# and hands, slightly larger eyes and feet, and a smaller, simpler nose and
# mouth, so the face reads at a distance and stays away from photo realism.
STYLE_TARGETS = {
    "head-scale-vert-incr": 0.35,
    "head-scale-horiz-incr": 0.35,
    "head-scale-depth-incr": 0.3,
    "neck-scale-horiz-incr": 0.15,
    "l-hand-scale-incr": 0.35,
    "r-hand-scale-incr": 0.35,
    "l-foot-scale-incr": 0.15,
    "r-foot-scale-incr": 0.15,
    "l-eye-scale-incr": 0.3,
    "r-eye-scale-incr": 0.3,
    "nose-scale-vert-decr": 0.2,
    "nose-scale-depth-decr": 0.25,
    "nose-hump-decr": 0.5,
    "nose-nostrils-width-decr": 0.3,
    "mouth-scale-horiz-decr": 0.1,
}

# MakeHuman system assets (CC0), by path under MPFB's user data directory.
EYES = "eyes/low-poly/low-poly.mhclo"
EYEBROWS = "eyebrows/eyebrow001/eyebrow001.mhclo"
EYELASHES = "eyelashes/eyelashes01/eyelashes01.mhclo"
EYE_TEXTURE = "eyes/materials/brownlight_eye.png"
# The skin texture is the mean of these two, so it is neither male nor female.
SKIN_TEXTURES = [
    "skins/young_caucasian_male/young_lightskinned_male_diffuse.png",
    "skins/young_caucasian_female/young_lightskinned_female_diffuse.png",
]

# Underwear is cut from the body: the faces that these bones carry most of
# and whose centres lie between these heights (metres, relative to the named
# bone's head), pushed out along the normals. Edge vertices this close to one
# of the heights are moved onto it, so the hems run level.
UNDERWEAR_OFFSET = 0.006
UNDERWEAR_HEM_SNAP = 0.03
BRIEFS = {"bones": {"pelvis", "spine_01", "thigh_l", "thigh_r"},
          "from": ("thigh_l", -0.13), "to": ("spine_01", 0.03)}
TOP = {"bones": {"spine_02", "spine_03"},
       "from": ("spine_03", 0.0), "to": ("spine_03", 0.20)}

# Ambient occlusion per vertex: rays per vertex and how far they look.
AO_RAYS = 64
AO_DISTANCE = 0.12

# The painterly filter (stylise()).
SKIN_SIZE = 2048
KUWAHARA_RADIUS = {"skin": 6, "eyes": 5}
# How much of the photo texture's local light and dark is kept (1: all of
# it). The shader paints the shading; the texture only keeps colour zones.
CONTRAST = {"skin": 0.75, "eyes": 1.0}
COLOUR_BANDS = 8
BAND_SOFTNESS = 0.6
SATURATION = {"skin": 1.1, "eyes": 0.9}

# Material (surface) names; the Godot import maps each to a .tres material.
MATERIALS = {
    "Body": "body_skin",
    "Underwear": "underwear",
    "Eyes": "eyes",
    "Eyebrows": "eyebrows",
    "Eyelashes": "eyelashes",
}


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog="build_base_body.py")
    parser.add_argument("--out", metavar="DIR", default=DEFAULT_OUT,
                        help="where to write the .glb and textures (default: %(default)s)")
    return parser.parse_args(argv)


def mpfb(name):
    """Imports MPFB's `services.<name>` from whichever extension repository holds it."""
    for repo in ("blender_org", "user_default"):
        try:
            return importlib.import_module(f"bl_ext.{repo}.mpfb.services.{name}")
        except ImportError:
            continue
    sys.exit(
        "build_base_body.py: the MPFB extension is not installed or not enabled. Install it with\n"
        "  blender --online-mode --command extension install --sync --enable mpfb"
    )


def asset_path(relative):
    """The absolute path of a MakeHuman system asset, or exits if it is missing."""
    location = mpfb("locationservice").LocationService
    path = os.path.join(location.get_user_data(), relative)
    if not os.path.isfile(path):
        sys.exit(f"build_base_body.py: missing {relative}; load the MakeHuman system assets pack "
                 "(docs/DESIGN.md, \"Tech choices\")")
    return path


# --- The human ---------------------------------------------------------------


def build_human():
    human = mpfb("humanservice").HumanService
    targets = mpfb("targetservice").TargetService

    basemesh = human.create_human(macro_detail_dict=MACROS)
    for name, weight in STYLE_TARGETS.items():
        path = targets.target_full_path(name)
        if not path:
            sys.exit(f"build_base_body.py: MPFB has no target '{name}'")
        targets.load_target(basemesh, path, weight=weight)
    # Bakes macros and style into the mesh; the sliders come later (#36).
    targets.bake_targets(basemesh)

    rig = human.add_builtin_rig(basemesh, RIG)
    if rig is None:
        sys.exit(f"build_base_body.py: MPFB has no built-in rig '{RIG}'")

    parts = {}
    for name, relative in (("Eyes", EYES), ("Eyebrows", EYEBROWS), ("Eyelashes", EYELASHES)):
        parts[name] = human.add_mhclo_asset(asset_path(relative), basemesh, asset_type=name,
                                            subdiv_levels=0, material_type="NONE")
    mpfb("exportservice").ExportService.bake_modifiers_remove_helpers(basemesh, bake_masks=True)
    parts["Body"] = basemesh
    return rig, parts


def bone_weights(obj, bones):
    """The summed weight of [bones] on each vertex of a mesh."""
    groups = {group.index for group in obj.vertex_groups if group.name in bones}
    return [sum(element.weight for element in vertex.groups if element.group in groups)
            for vertex in obj.data.vertices]


def make_underwear(rig, body):
    """Copies the body faces of the briefs and the top into a new mesh, pushed
    out a little, keeping the body's UVs, colours and weights. A face is kept
    when its centre lies between the part's heights and the part's bones
    carry most of its weight; the hems are then levelled to those heights."""
    def height(spec):
        bone, offset = spec
        return (rig.matrix_world @ rig.data.bones[bone].head_local).z + offset

    mesh = body.data
    keep = set()
    hems = []
    for part in (BRIEFS, TOP):
        low, high = height(part["from"]), height(part["to"])
        hems += [low, high]
        weights = bone_weights(body, part["bones"])
        for polygon in mesh.polygons:
            weight = sum(weights[i] for i in polygon.vertices) / len(polygon.vertices)
            if low <= polygon.center.z <= high and weight >= 0.5:
                keep.add(polygon.index)

    underwear = body.copy()
    underwear.data = body.data.copy()
    underwear.name = underwear.data.name = "Underwear"
    bpy.context.collection.objects.link(underwear)
    work = bmesh.new()
    work.from_mesh(underwear.data)
    work.faces.ensure_lookup_table()
    bmesh.ops.delete(work, geom=[f for f in work.faces if f.index not in keep], context="FACES")
    for vertex in work.verts:
        if vertex.is_boundary:
            nearest = min(hems, key=lambda z: abs(z - vertex.co.z))
            if abs(nearest - vertex.co.z) < UNDERWEAR_HEM_SNAP:
                vertex.co.z = nearest
    work.normal_update()
    for vertex in work.verts:
        vertex.co += vertex.normal * UNDERWEAR_OFFSET
    work.to_mesh(underwear.data)
    work.free()
    return underwear


def bake_vertex_ao(obj):
    """Writes ambient occlusion, 1 open to 0 enclosed, into the mesh's
    "Color" attribute, from rays cast against the mesh itself."""
    mesh = obj.data
    tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
    # A fixed spiral of directions over the hemisphere, so reruns agree.
    directions = []
    golden = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(AO_RAYS):
        z = 1.0 - (i + 0.5) / AO_RAYS
        r = math.sqrt(max(0.0, 1.0 - z * z))
        directions.append(Vector((math.cos(golden * i) * r, math.sin(golden * i) * r, z)))
    up = Vector((0.0, 0.0, 1.0))
    values = []
    for vertex in mesh.vertices:
        normal = vertex.normal.normalized()
        basis = up.rotation_difference(normal).to_matrix()
        origin = vertex.co + normal * 0.002
        open_weight = total = 0.0
        for direction in directions:
            world = basis @ direction
            cosine = max(world.dot(normal), 0.0)
            total += cosine
            hit = tree.ray_cast(origin, world, AO_DISTANCE)
            if hit[0] is None:
                open_weight += cosine
            else:
                open_weight += cosine * (hit[3] / AO_DISTANCE) ** 2
        values.append(open_weight / total if total > 0.0 else 1.0)
    attribute = mesh.color_attributes.new("Color", "BYTE_COLOR", "POINT")
    for i, value in enumerate(values):
        attribute.data[i].color = (value, value, value, 1.0)
    mesh.color_attributes.active_color = attribute


def assign_materials(parts):
    for name, obj in parts.items():
        obj.name = name
        obj.data.name = name
        obj.data.materials.clear()
        material = bpy.data.materials.get(MATERIALS[name]) or bpy.data.materials.new(MATERIALS[name])
        obj.data.materials.append(material)
        for polygon in obj.data.polygons:
            polygon.material_index = 0
        for modifier in list(obj.modifiers):
            if modifier.type != "ARMATURE":
                obj.modifiers.remove(modifier)


# --- Textures ----------------------------------------------------------------


def load_rgba(path, size=None):
    """An image as a float array [rows from the top, columns, RGBA] in 0..1."""
    image = bpy.data.images.load(path)
    if size and tuple(image.size) != (size, size):
        image.scale(size, size)
    width, height = image.size
    pixels = numpy.empty(width * height * 4, dtype=numpy.float32)
    image.pixels.foreach_get(pixels)
    bpy.data.images.remove(image)
    return pixels.reshape(height, width, 4)[::-1].copy()


def write_png(path, rgba):
    """Writes a float RGBA array (rows from the top) as an 8-bit PNG. Written
    here rather than by Blender, so the bytes do not depend on Blender's
    colour management."""
    data = numpy.clip(numpy.rint(rgba * 255.0), 0, 255).astype(numpy.uint8)
    height, width = data.shape[:2]
    raw = b"".join(b"\x00" + data[y].tobytes() for y in range(height))

    def chunk(kind, payload):
        return (struct.pack(">I", len(payload)) + kind + payload
                + struct.pack(">I", zlib.crc32(kind + payload) & 0xFFFFFFFF))

    with open(path, "wb") as png:
        png.write(b"\x89PNG\r\n\x1a\n")
        png.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)))
        png.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        png.write(chunk(b"IEND", b""))


def box_mean(values, radius):
    """Mean of each pixel's (2r+1)² neighbourhood, edges clamped."""
    padded = numpy.pad(values, ((radius + 1, radius), (radius + 1, radius)) + ((0, 0),) * (values.ndim - 2),
                       mode="edge")
    total = padded.cumsum(0).cumsum(1)
    size = 2 * radius + 1
    window = (total[size:, size:] - total[:-size, size:] - total[size:, :-size] + total[:-size, :-size])
    return window / float(size * size)


def kuwahara(rgb, radius):
    """The Kuwahara filter: each pixel takes the mean colour of whichever of
    its four overlapping quadrants is the most uniform. It flattens texture
    into strokes of even colour and keeps the edges, which reads as painted."""
    half = radius // 2 + 1
    luminance = rgb @ numpy.array([0.299, 0.587, 0.114], dtype=numpy.float32)
    mean = box_mean(rgb, half)
    lum_mean = box_mean(luminance, half)
    variance = box_mean(luminance * luminance, half) - lum_mean * lum_mean
    shifts = [(-half, -half), (-half, half), (half, -half), (half, half)]
    best_variance = None
    result = None
    for dy, dx in shifts:
        shifted_variance = numpy.roll(variance, (dy, dx), axis=(0, 1))
        shifted_mean = numpy.roll(mean, (dy, dx), axis=(0, 1))
        if best_variance is None:
            best_variance, result = shifted_variance, shifted_mean
        else:
            better = shifted_variance < best_variance
            best_variance = numpy.where(better, shifted_variance, best_variance)
            result = numpy.where(better[..., None], shifted_mean, result)
    return result


def soft_bands(rgb, saturation):
    """Pulls each pixel's brightness towards COLOUR_BANDS levels with soft
    edges and lifts the saturation a little, like a limited painted palette."""
    luminance = rgb @ numpy.array([0.299, 0.587, 0.114], dtype=numpy.float32)
    scaled = luminance * (COLOUR_BANDS - 1)
    base = numpy.floor(scaled)
    fraction = scaled - base
    edge = 0.5 - BAND_SOFTNESS / 2.0
    stepped = (base + numpy.clip((fraction - edge) / max(BAND_SOFTNESS, 1e-4), 0.0, 1.0)) / (COLOUR_BANDS - 1)
    ratio = numpy.where(luminance > 1e-4, stepped / numpy.maximum(luminance, 1e-4), 1.0)
    banded = rgb * ratio[..., None]
    grey = (banded @ numpy.array([0.299, 0.587, 0.114], dtype=numpy.float32))[..., None]
    return numpy.clip(grey + (banded - grey) * saturation, 0.0, 1.0)


def stylise(rgba, kind):
    """The painterly look: Kuwahara strokes twice, the local contrast taken
    down, then soft colour bands."""
    radius = KUWAHARA_RADIUS[kind]
    rgb = rgba[..., :3]
    rgb = kuwahara(kuwahara(rgb, radius), max(2, radius // 2))
    local_mean = box_mean(rgb, 48)
    rgb = local_mean + (rgb - local_mean) * CONTRAST[kind]
    out = rgba.copy()
    out[..., :3] = soft_bands(rgb, SATURATION[kind])
    return out


def write_textures(out_dir):
    skins = [load_rgba(asset_path(path), SKIN_SIZE) for path in SKIN_TEXTURES]
    skin = sum(skins) / len(skins)
    skin[..., 3] = 1.0
    write_png(os.path.join(out_dir, "skin_albedo.png"), stylise(skin, "skin"))

    eyes = load_rgba(asset_path(EYE_TEXTURE), 512)
    eyes[..., 3] = 1.0
    write_png(os.path.join(out_dir, "eyes_albedo.png"), stylise(eyes, "eyes"))

    # Brows and lashes keep their alpha (the shader cuts them out) and take a
    # single dark colour from the shader; only the alpha matters here.
    for name, relative in (("eyebrows", EYEBROWS), ("eyelashes", EYELASHES)):
        source = load_rgba(asset_path(relative.replace(".mhclo", ".png")), 512)
        out = numpy.ones_like(source)
        out[..., 3] = source[..., 3]
        write_png(os.path.join(out_dir, f"{name}_albedo.png"), out)


# --- Export ------------------------------------------------------------------


def export_glb(path, rig, parts):
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for obj in parts.values():
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_skins=True,
        export_morph=False,
        export_animations=False,
        export_materials="EXPORT",
        export_image_format="NONE",
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_tangents=False,
        export_extras=False,
    )


def main():
    args = parse_args()
    out_dir = os.path.abspath(args.out)
    os.makedirs(out_dir, exist_ok=True)

    bpy.ops.wm.read_homefile(use_empty=True)
    rig, parts = build_human()
    rig.name = rig.data.name = "Armature"
    bake_vertex_ao(parts["Body"])
    parts["Underwear"] = make_underwear(rig, parts["Body"])
    assign_materials(parts)

    # Exported facing +Z (glTF's front), with the feet at y = 0.
    export_glb(os.path.join(out_dir, "base_body.glb"), rig, parts)
    write_textures(out_dir)

    top = max((rig.matrix_world @ v.co).z for v in parts["Body"].data.vertices)
    print(f"build_base_body: {len(parts['Body'].data.vertices)} body vertices, "
          f"{len(rig.data.bones)} bones, {top:.3f} m tall; wrote {out_dir}")


main()

"""Builds the player's base body (docs/DESIGN.md, "Player character" and
"Art direction").

    tools/blender/run.sh tools/blender/build_base_body.py [--only base_body] [--force] [--out DIR]

Creates a neutral MPFB human with lightly stylised proportions, on MPFB's
game-engine rig, with low-poly eyes, eyebrows, eyelashes and simple scripted
underwear, and writes to assets/characters/base_body/ (or DIR):

- base_body.glb: the skinned meshes Body, Underwear, Eyes, Eyebrows and
  Eyelashes on the 53-bone rig, at 1 unit = 1 m, facing +Z. It carries no
  textures; Godot gives each surface a painterly material
  (assets/characters/base_body/*.tres, see the .glb.import file). The Body and
  Underwear carry a per-vertex ambient-occlusion term in their vertex colour,
  which the skin shader paints in, and their body zone in its alpha (see
  ZONES below), so the game can hide the zones a gear piece covers.
  Every mesh carries the slider blend shapes (BODY_SLIDERS, FACE_SLIDERS and
  the race extras' RACE_SHAPES below; data/characters/sliders.json maps the
  game's sliders onto them),
  stored as sparse accessors (see fill_sparse_byte_offsets()).
- zones.json: the body zones' names, in the order of their index, and how
  the alpha holds the index.
- blend_shapes.json: the blend shapes' manifest: each one's group (body or
  face), how far it moves each bone's joint, which the mesh cannot carry
  (see CharacterAppearance in scripts/characters/), and how it scales and
  moves the cranium, which a helmet follows (fit_head()).
- skin_albedo.png, eyes_albedo.png, eyebrows_albedo.png and
  eyelashes_albedo.png: the stylised textures (see stylise() below). The
  eyes' irises are grey, so the eye shader can colour them.
- eyes_iris_mask.png: white on the irises, black elsewhere (see
  iris_mask() below); the eye shader multiplies the iris by the character's
  eye colour through it.

The body is one asset, "base_body" (tools/asset_manifest.json,
docs/DESIGN.md, "Asset lifecycle"): a run builds it only when one of its
files is missing or draft, or when it is named (--only base_body, or
--all), and refuses to overwrite it while it is approved without --force
(tools/blender/asset_manifest.py). With --out outside the repo, the
manifest is not read and the body is always built. Rebuilding the approved
body is a change of its own; refit the gear afterwards
(tools/blender/fit_gear.py --all --force).

A face shape that moves the cranium (the top and back of the head) by more
than CRANIUM_TOLERANCE fails the build, so a helmet only has to follow the
head-size bone scale. --check-face-target NAME adds the MPFB target NAME as an
extra face shape, to see that check fail (use --out with a scratch
directory, so the approved body is not in the way).

Every setting is in this file; nothing comes from a .blend, so a rerun writes
the same files. The source assets are MPFB's CC0 base mesh, targets and rig,
and the CC0 MakeHuman system assets pack (eyes, eyebrows, eyelashes, skins);
see docs/DESIGN.md, "Tech choices".
"""

import argparse
import importlib
import json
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

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_manifest  # noqa: E402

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

# The iris mask (iris_mask()): the eye texture's saturation, averaged over a
# (2r+1)² box, rises from IRIS_SATURATION[0] (whites: 0) to
# IRIS_SATURATION[1] (iris: 1). The irises are made grey, with their mean
# brightness at IRIS_BRIGHTNESS, so an eye colour multiplies a light iris.
IRIS_MASK_RADIUS = 6
IRIS_SATURATION = (0.28, 0.42)
IRIS_BRIGHTNESS = 0.8

# --- Body zones -----------------------------------------------------------------
#
# The body is split into zones that a gear piece can hide (docs/DESIGN.md,
# "Gear"): each Body and Underwear vertex carries its zone's index i in its
# vertex colour's alpha, as (i + 0.5) / ZONE_LEVELS; an alpha of 1 (the eyes,
# brows and lashes, which have no vertex colour) is no zone. A vertex's zone
# is the one whose bones carry most of its weight. The head bone's vertices
# are split three ways: MPFB's "ears" group is "ears"; in front of the ears
# and below FACE_ABOVE_BROWS over the top of the eyebrows is "face"; the
# rest (the cranium, the back of the head and the jaw behind the ears) is
# "head". The hips stay apart from the torso, so a chest piece that stops at
# the hip can hide the torso alone. The upper arm's vertices within
# SHOULDER_SHARE of the way from the shoulder joint to the elbow are
# "shoulders", the rest "upper_arms": a short sleeve hides the shoulders, so
# the arm cannot show through the sleeve or the armpit when it comes down
# from the rest pose.
ZONE_LEVELS = 16
ZONES = {
    "head": {"head"},
    "face": set(),
    "ears": set(),
    "neck": {"neck_01"},
    "torso": {"spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"},
    "hips": {"Root", "pelvis"},
    "shoulders": set(),
    "upper_arms": {"upperarm_l", "upperarm_r"},
    "forearms": {"lowerarm_l", "lowerarm_r"},
    "hands": {f"{finger}_0{i}_{side}" for finger in ("index", "middle", "pinky", "ring", "thumb")
              for i in (1, 2, 3) for side in "lr"} | {"hand_l", "hand_r"},
    "thighs": {"thigh_l", "thigh_r"},
    "shins": {"calf_l", "calf_r"},
    "feet": {"foot_l", "foot_r", "ball_l", "ball_r"},
}
FACE_ABOVE_BROWS = 0.02
SHOULDER_SHARE = 0.36

# Material (surface) names; the Godot import maps each to a .tres material.
MATERIALS = {
    "Body": "body_skin",
    "Underwear": "underwear",
    "Eyes": "eyes",
    "Eyebrows": "eyebrows",
    "Eyelashes": "eyelashes",
}


# --- Slider blend shapes ------------------------------------------------------
#
# Every slider is two-sided: it has a "<slider>_neg" and a "<slider>_pos"
# blend shape, the shape at its two ends (MakeHuman's "decr" and "incr"
# targets, which are not mirror images of each other). Each end is what
# changes from the base body: MPFB macro values ({"macros": ...}, MPFB's 0..1
# macro sliders, replacing MACROS' values) or MPFB targets with weights
# ({"targets": ...}). data/characters/sliders.json maps the game's sliders
# onto these shapes; a test checks that the two agree.


def macros(**values):
    return {"macros": values}


def targets(*names, weight=1.0):
    return {"targets": {name: weight for name in names}}


def both(name, weight=1.0):
    """An MPFB target on both sides of the face or body ("l-" and "r-")."""
    return targets("l-" + name, "r-" + name, weight=weight)


BODY_SLIDERS = {
    "height": (macros(height=0.0), macros(height=1.0)),
    "weight": (macros(weight=0.0), macros(weight=1.0)),
    "muscle": (macros(muscle=0.0), macros(muscle=1.0)),
    # Feminine (MPFB gender 0) to masculine (gender 1).
    "masculinity": (macros(gender=0.0), macros(gender=1.0)),
    "chest": (targets("measure-bust-circ-decr"), targets("measure-bust-circ-incr")),
    "shoulders": (targets("measure-shoulder-dist-decr"), targets("measure-shoulder-dist-incr")),
    "waist": (targets("measure-waist-circ-decr"), targets("measure-waist-circ-incr")),
    "hips": (targets("measure-hips-circ-decr"), targets("measure-hips-circ-incr")),
    "torso_length": (targets("measure-napetowaist-dist-decr"), targets("measure-napetowaist-dist-incr")),
    "leg_length": (targets("measure-upperleg-height-decr", "measure-lowerleg-height-decr"),
                   targets("measure-upperleg-height-incr", "measure-lowerleg-height-incr")),
    "arm_length": (targets("measure-upperarm-length-decr", "measure-lowerarm-length-decr"),
                   targets("measure-upperarm-length-incr", "measure-lowerarm-length-incr")),
    "hand_size": (both("hand-scale-decr"), both("hand-scale-incr")),
    "foot_size": (both("foot-scale-decr"), both("foot-scale-incr")),
    "neck_thickness": (targets("measure-neck-circ-decr"), targets("measure-neck-circ-incr")),
    "neck_length": (targets("measure-neck-height-decr"), targets("measure-neck-height-incr")),
}

FACE_SLIDERS = {
    "brow_height": (targets("eyebrows-trans-down"), targets("eyebrows-trans-up")),
    "brow_angle": (targets("eyebrows-angle-down"), targets("eyebrows-angle-up")),
    "brow_ridge": (targets("eyebrows-trans-backward"), targets("eyebrows-trans-forward")),
    "eye_size": (both("eye-scale-decr"), both("eye-scale-incr")),
    "eye_spacing": (both("eye-trans-in"), both("eye-trans-out")),
    "eye_height": (both("eye-trans-down"), both("eye-trans-up")),
    # corner1 is the outer corner of the eye: down to up tilts the eyes.
    "eye_tilt": (both("eye-corner1-down"), both("eye-corner1-up")),
    "nose_length": (targets("nose-scale-vert-decr"), targets("nose-scale-vert-incr")),
    "nose_width": (targets("nose-scale-horiz-decr"), targets("nose-scale-horiz-incr")),
    "nose_bridge": (targets("nose-hump-decr"), targets("nose-hump-incr")),
    "nose_tip": (targets("nose-point-down"), targets("nose-point-up")),
    "nostrils": (targets("nose-flaring-decr"), targets("nose-flaring-incr")),
    "nose_depth": (targets("nose-scale-depth-decr"), targets("nose-scale-depth-incr")),
    "cheekbones": (both("cheek-bones-decr"), both("cheek-bones-incr")),
    "cheek_fullness": (both("cheek-volume-decr"), both("cheek-volume-incr")),
    "jaw_width": (targets("chin-bones-decr"), targets("chin-bones-incr")),
    "jaw_angle": (targets("chin-jaw-drop-decr"), targets("chin-jaw-drop-incr")),
    "chin_length": (targets("chin-height-decr"), targets("chin-height-incr")),
    "chin_width": (targets("chin-width-decr"), targets("chin-width-incr")),
    "chin_cleft": (targets("chin-cleft-decr"), targets("chin-cleft-incr")),
    "chin_projection": (targets("chin-prominent-decr"), targets("chin-prominent-incr")),
    "mouth_width": (targets("mouth-scale-horiz-decr"), targets("mouth-scale-horiz-incr")),
    "mouth_height": (targets("mouth-trans-down"), targets("mouth-trans-up")),
    "mouth_corners": (targets("mouth-angles-down"), targets("mouth-angles-up")),
    "upper_lip": (targets("mouth-upperlip-volume-decr"), targets("mouth-upperlip-volume-incr")),
    "lower_lip": (targets("mouth-lowerlip-volume-decr"), targets("mouth-lowerlip-volume-incr")),
    # At full weight, the ear-scale targets pull the skin behind the ears off
    # the cranium (about 2.7 mm).
    "ear_size": (both("ear-scale-decr", 0.7), both("ear-scale-incr", 0.7)),
    "ear_angle": (both("ear-flap-decr"), both("ear-flap-incr")),
    "ear_rotation": (both("ear-rot-backward"), both("ear-rot-forward")),
    "ear_lobes": (both("ear-lobe-decr"), both("ear-lobe-incr")),
}

# --- Race extras ---------------------------------------------------------------
#
# One-shape sliders (0..1) that only some races have (data/characters/
# races.json lists each race's extras): the shape at full weight, where the
# shared sliders cannot reach. Each is MPFB targets with weights, or a
# scripted sculpt ({"sculpt": name}, a function in SCULPTS below), and a
# group, as above. The shape is named after the slider.


def sculpt(name):
    return {"sculpt": name}


RACE_SHAPES = {
    # The elf's ears (sculpted: MPFB's pointed-ear targets move the tip by 2 cm
    # at most): longer, pointed, and swept back.
    "elf_ear_length": ("face", sculpt("ear_length")),
    "elf_ear_point": ("face", sculpt("ear_point")),
    "elf_ear_angle": ("face", sculpt("ear_angle")),
    # The dwarf's build: a broad, deep trunk, thick arms and legs, big hands
    # and feet, a thick neck and shorter legs, beyond the shared sliders.
    # On the arms, MPFB's "scale-horiz" targets scale along the arm (they
    # lengthen it by a quarter), so the arms thicken through "scale-vert"
    # and "scale-depth", the two directions across it.
    "dwarf_build": ("body", {"targets": {
        "torso-scale-horiz-incr": 0.8,
        "torso-scale-depth-incr": 0.8,
        "measure-shoulder-dist-incr": 0.6,
        "l-upperarm-scale-vert-incr": 1.0, "r-upperarm-scale-vert-incr": 1.0,
        "l-upperarm-scale-depth-incr": 1.0, "r-upperarm-scale-depth-incr": 1.0,
        "l-upperarm-muscle-incr": 0.6, "r-upperarm-muscle-incr": 0.6,
        "l-lowerarm-scale-vert-incr": 1.0, "r-lowerarm-scale-vert-incr": 1.0,
        "l-lowerarm-scale-depth-incr": 1.0, "r-lowerarm-scale-depth-incr": 1.0,
        "l-upperleg-scale-horiz-incr": 0.7, "r-upperleg-scale-horiz-incr": 0.7,
        "l-upperleg-scale-depth-incr": 0.7, "r-upperleg-scale-depth-incr": 0.7,
        "l-lowerleg-scale-horiz-incr": 0.7, "r-lowerleg-scale-horiz-incr": 0.7,
        "l-lowerleg-scale-depth-incr": 0.7, "r-lowerleg-scale-depth-incr": 0.7,
        "upperlegs-height-decr": 0.6,
        "lowerlegs-height-decr": 0.6,
        "l-hand-scale-incr": 0.5, "r-hand-scale-incr": 0.5,
        "l-hand-fingers-diameter-incr": 1.0, "r-hand-fingers-diameter-incr": 1.0,
        "l-foot-scale-horiz-incr": 0.6, "r-foot-scale-horiz-incr": 0.6,
        "neck-scale-horiz-incr": 0.6,
        "neck-scale-depth-incr": 0.4,
    }}),
    # The dwarf's heavy, low brow, beyond the brow-ridge slider (sculpted:
    # pushed further, MPFB's brow target makes a sharp shelf, and its
    # forehead targets move the cranium).
    "dwarf_brow": ("face", sculpt("brow")),
}

# The elf-ear sculpts work on the body vertices of MPFB's "ears" vertex group,
# per side. An ear vertex's share of a sculpt grows from 0 at EAR_PIVOT (a
# fraction of the ear's height, from its bottom) to 1 at its top, and from 0
# where the ear joins the head to 1 EAR_ROOT_FALLOFF (metres) away from it, so
# the root stays on the head. Lengths are in metres, at full weight.
EAR_PIVOT = 0.45
EAR_ROOT_FALLOFF = 0.006
EAR_LENGTH = 0.045
# The direction the ear grows in: up, a little back and out.
EAR_LENGTH_DIRECTION = (0.15, 0.4, 1.0)
EAR_POINT_PINCH = 0.75
EAR_POINT_RISE = 0.012
EAR_ANGLE_DEGREES = 25.0
EAR_ANGLE_SWEEP = 0.025
EAR_ANGLE_FLARE = 0.006

# The brow sculpt pushes the body's face forward and down around the brow
# line (the eyebrows' vertices), falling off with the distance d from it as
# exp(-(d / BROW_FALLOFF)^2), so the ridge is smooth and runs on across the
# bridge of the nose. Metres, at full weight.
BROW_FALLOFF = 0.014
BROW_FORWARD = 0.016
BROW_DOWN = 0.005

# The cranium, which no face shape may move by more than CRANIUM_TOLERANCE
# (metres): the body vertices the head bone carries at least half of that lie
# within CRANIUM_TOP of the crown, or more than CRANIUM_BEHIND behind the head
# bone's joint (behind the ears).
CRANIUM_TOLERANCE = 0.002
CRANIUM_TOP = 0.035
CRANIUM_BEHIND = 0.05
# A rigid head piece (a helmet) sits on the cranium and follows the head
# bone, but some body shapes grow or shrink the whole head (MPFB's height
# macro by about a fifth). So each shape's effect on the head is fitted as a
# uniform scale about the head joint plus an offset (fit_head()), over the
# head bone's body vertices (at least half its weight) that lie more than
# HEAD_FIT_ABOVE_BROWS above the eyebrows' top (the heavy brow moves the
# brow line's skin), or behind the head joint and above the ears' bottom,
# leaving out the ears; the game
# scales and moves a head piece by the blend of these. A fit whose scale or
# offset is below HEAD_FIT_EPSILON (a share, or metres) is left out.
HEAD_FIT_EPSILON = 0.0001
HEAD_FIT_ABOVE_BROWS = 0.03
# A bone whose joint a shape moves by less than this (metres) is left out of
# the manifest, and the manifest's offsets are rounded to it.
BONE_EPSILON = 0.0001


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog="build_base_body.py")
    parser.add_argument("--out", metavar="DIR", default=DEFAULT_OUT,
                        help="where to write the .glb and textures (default: %(default)s)")
    parser.add_argument("--check-face-target", metavar="NAME", action="append", default=[],
                        help="add MPFB target NAME as an extra face shape, to see the cranium check")
    asset_manifest.add_arguments(parser)
    return parser.parse_args(argv)


def mpfb(name, package="services"):
    """Imports MPFB's `<package>.<name>` from whichever extension repository holds it."""
    for repo in ("blender_org", "user_default"):
        try:
            return importlib.import_module(f"bl_ext.{repo}.mpfb.{package}.{name}")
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


def target_path(name):
    path = mpfb("targetservice").TargetService.target_full_path(name)
    if not path:
        sys.exit(f"build_base_body.py: MPFB has no target '{name}'")
    return path


def shaped_human(macro_values):
    """A new MPFB human with [macro_values] and the style targets baked in."""
    targets = mpfb("targetservice").TargetService
    basemesh = mpfb("humanservice").HumanService.create_human(macro_detail_dict=macro_values)
    for name, weight in STYLE_TARGETS.items():
        targets.load_target(basemesh, target_path(name), weight=weight)
    targets.bake_targets(basemesh)
    return basemesh


def build_human():
    """The base human, its rig and its eyes, eyebrows and eyelashes, with
    the helper geometry still on the body (the shapes are sampled on it)."""
    human = mpfb("humanservice").HumanService
    basemesh = shaped_human(MACROS)
    rig = human.add_builtin_rig(basemesh, RIG)
    if rig is None:
        sys.exit(f"build_base_body.py: MPFB has no built-in rig '{RIG}'")

    proxies = {}
    for name, relative in (("Eyes", EYES), ("Eyebrows", EYEBROWS), ("Eyelashes", EYELASHES)):
        proxies[name] = human.add_mhclo_asset(asset_path(relative), basemesh, asset_type=name,
                                              subdiv_levels=0, material_type="NONE")
    return basemesh, rig, proxies


def finish_body(basemesh):
    """Removes the helper geometry, keeping each remaining vertex's index on
    the full mesh in its "source_index" attribute."""
    indices = basemesh.data.attributes.new("source_index", "INT", "POINT")
    indices.data.foreach_set("value", list(range(len(basemesh.data.vertices))))
    mpfb("exportservice").ExportService.bake_modifiers_remove_helpers(basemesh, bake_masks=True)


# --- Slider shapes -----------------------------------------------------------


def coords(mesh):
    values = numpy.empty(len(mesh.vertices) * 3, dtype=numpy.float64)
    mesh.vertices.foreach_get("co", values)
    return values.reshape(-1, 3)


def set_coords(mesh, values):
    mesh.vertices.foreach_set("co", values.astype(numpy.float32).ravel())
    mesh.update()


def bone_heads(rig):
    return {bone.name: numpy.array(bone.head_local, dtype=numpy.float64) for bone in rig.data.bones}


def target_offsets(basemesh, spec):
    """The vertex offsets of MPFB targets with weights, on the full mesh."""
    targets = mpfb("targetservice").TargetService
    base = coords(basemesh.data)
    offsets = numpy.zeros_like(base)
    for name, weight in spec.items():
        key = targets.load_target(basemesh, target_path(name), weight=1.0)
        shaped = numpy.empty(base.size, dtype=numpy.float64)
        key.data.foreach_get("co", shaped)
        offsets += (shaped.reshape(-1, 3) - base) * weight
        for block in list(basemesh.data.shape_keys.key_blocks)[::-1]:
            basemesh.shape_key_remove(block)
    return offsets


def macro_offsets(base, values):
    """The vertex offsets from the base body ([base], the full mesh's
    vertices) to one with other macro values."""
    other = shaped_human(dict(MACROS, **values))
    offsets = coords(other.data) - base
    mesh = other.data
    bpy.data.objects.remove(other)
    bpy.data.meshes.remove(mesh)
    return offsets


def smoothstep(values):
    return values * values * (3.0 - 2.0 * values)


def in_group(obj, name):
    """Whether each vertex of [obj] has at least half weight in vertex group [name]."""
    index = obj.vertex_groups[name].index
    return numpy.array([any(g.group == index and g.weight > 0.5 for g in vertex.groups)
                        for vertex in obj.data.vertices])


class Subject:
    """What the sculpts work on: the full body mesh at rest ([base], its
    vertices), its rig and its proxies' vertices at rest ([proxies], by
    name); the regions they need are worked out once, when first asked
    for."""

    def __init__(self, basemesh, base, rig, proxies):
        self.basemesh = basemesh
        self.base = base
        self.rig = rig
        self.proxies = proxies
        self._ears = None
        self._body = None

    @property
    def body(self):
        if self._body is None:
            self._body = in_group(self.basemesh, "body")
        return self._body

    @property
    def ears(self):
        if self._ears is None:
            self._ears = ear_regions(self.basemesh, self.base, self.body)
        return self._ears


def ear_regions(basemesh, base, body):
    """The two ears, for the ear sculpts: for each, its side (1 left, -1
    right), its vertices on the full mesh and, per vertex, its height share
    (0 at EAR_PIVOT, 1 at the ear's top) and root share (0 where the ear
    joins the head, 1 from EAR_ROOT_FALLOFF away), and the ear's pivot and
    top."""
    mesh = basemesh.data
    ear = in_group(basemesh, "ears") & body
    edges = numpy.empty(len(mesh.edges) * 2, dtype=numpy.int64)
    mesh.edges.foreach_get("vertices", edges)
    first, second = edges.reshape(-1, 2).T
    root = numpy.zeros(len(base), dtype=bool)
    for here, there in ((first, second), (second, first)):
        root[here[ear[here] & ~ear[there] & body[there]]] = True
    regions = []
    for side in (1.0, -1.0):
        mine = ear & (base[:, 0] * side > 0.0)
        indices = numpy.nonzero(mine)[0]
        points = base[indices]
        roots = base[root & mine]
        distance = numpy.linalg.norm(points[:, None, :] - roots[None, :, :], axis=2).min(axis=1)
        low, top = points[:, 2].min(), points[:, 2].max()
        pivot = low + EAR_PIVOT * (top - low)
        regions.append({
            "side": side,
            "indices": indices,
            "points": points,
            "height": numpy.clip((points[:, 2] - pivot) / (top - pivot), 0.0, 1.0),
            "root": smoothstep(numpy.clip(distance / EAR_ROOT_FALLOFF, 0.0, 1.0)),
            "pivot": numpy.array([points[:, 0].mean(), points[:, 1].mean(), pivot]),
            "tip": points[numpy.argmax(points[:, 2])],
        })
    return regions


def sculpt_ear_length(subject, offsets):
    """The upper ear grows up, a little back and out."""
    direction = numpy.array(EAR_LENGTH_DIRECTION, dtype=numpy.float64)
    direction /= numpy.linalg.norm(direction)
    for ear in subject.ears:
        share = ear["height"] ** 1.5 * ear["root"]
        offsets[ear["indices"]] += share[:, None] * EAR_LENGTH * direction * (ear["side"], 1.0, 1.0)


def sculpt_ear_point(subject, offsets):
    """The upper ear narrows (front to back) to its top, which rises a
    little: a point."""
    for ear in subject.ears:
        share = ear["root"]
        pinch = (ear["tip"][1] - ear["points"][:, 1]) * EAR_POINT_PINCH * ear["height"] ** 2 * share
        offsets[ear["indices"], 1] += pinch
        offsets[ear["indices"], 2] += EAR_POINT_RISE * ear["height"] ** 4 * share


def sculpt_ear_angle(subject, offsets):
    """The upper ear tilts back (about the ear's own sideways axis), its top
    sweeps back (so a lengthened ear grows back as well as up) and it flares
    out a little."""
    angle = math.radians(EAR_ANGLE_DEGREES)
    cosine, sine = math.cos(angle), math.sin(angle)
    for ear in subject.ears:
        share = ear["height"] * ear["root"]
        relative = ear["points"] - ear["pivot"]
        # Blender's back is +Y: the top (+Z) turns towards +Y.
        turned_y = relative[:, 1] * cosine + relative[:, 2] * sine
        turned_z = -relative[:, 1] * sine + relative[:, 2] * cosine
        offsets[ear["indices"], 1] += (turned_y - relative[:, 1]) * share
        offsets[ear["indices"], 2] += (turned_z - relative[:, 2]) * share
        offsets[ear["indices"], 1] += EAR_ANGLE_SWEEP * ear["height"] ** 1.5 * ear["root"]
        offsets[ear["indices"], 0] += ear["side"] * EAR_ANGLE_FLARE * ear["height"] ** 2 * ear["root"]


def sculpt_brow(subject, offsets):
    """A heavy, low brow: the face around the brow line pushed forward and
    down."""
    base = subject.base
    brows = subject.proxies["Eyebrows"]
    joint = subject.rig.data.bones["head"].head_local
    # The front of the face near the brows (Blender's front is -Y).
    near = subject.body & (base[:, 1] < joint.y - 0.03) \
        & (numpy.abs(base[:, 2] - brows[:, 2].mean()) < 4.0 * BROW_FALLOFF)
    indices = numpy.nonzero(near)[0]
    distance = numpy.linalg.norm(base[indices][:, None, :] - brows[None, :, :], axis=2).min(axis=1)
    share = numpy.exp(-(distance / BROW_FALLOFF) ** 2)
    offsets[indices, 1] -= share * BROW_FORWARD
    offsets[indices, 2] -= share * BROW_DOWN


SCULPTS = {
    "ear_length": sculpt_ear_length,
    "ear_point": sculpt_ear_point,
    "ear_angle": sculpt_ear_angle,
    "brow": sculpt_brow,
}


def sculpt_offsets(subject, name):
    """The vertex offsets of the scripted sculpt [name], on the full mesh."""
    offsets = numpy.zeros_like(subject.base)
    SCULPTS[name](subject, offsets)
    return offsets


def sample_shapes(basemesh, rig, proxies, face_extra):
    """Each slider shape as offsets from the base body: of the full body mesh's
    vertices, of each proxy's vertices and of each bone's joint. The rig and
    the proxies are refitted to the shaped body to find theirs. Every shape
    keeps the soles where they were, so the feet stay on the ground."""
    refit_rig = mpfb("rigservice").RigService.refit_existing_armature
    clothes = mpfb("clothesservice").ClothesService
    mhclo_class = mpfb("mhclo", "entities.clothes").Mhclo
    mhclos = {}
    for name, relative in (("Eyes", EYES), ("Eyebrows", EYEBROWS), ("Eyelashes", EYELASHES)):
        mhclos[name] = mhclo_class()
        mhclos[name].load(asset_path(relative))
        mhclos[name].clothes = proxies[name]

    def fit():
        refit_rig(rig, basemesh)
        for name, proxy in proxies.items():
            clothes.fit_clothes_to_human(proxy, basemesh, mhclos[name], set_parent=False)

    base = coords(basemesh.data)
    base_bones = bone_heads(rig)
    base_proxies = {name: coords(proxy.data) for name, proxy in proxies.items()}
    body_group = basemesh.vertex_groups["body"].index
    body = numpy.array([any(g.group == body_group and g.weight > 0.5 for g in vertex.groups)
                        for vertex in basemesh.data.vertices])
    sole = base[body, 2].min()

    specs = {}
    for group, sliders in (("body", BODY_SLIDERS), ("face", FACE_SLIDERS)):
        for slider, ends in sliders.items():
            for suffix, spec in zip(("_neg", "_pos"), ends):
                specs[slider + suffix] = (group, spec)
    specs.update(RACE_SHAPES)
    for name in face_extra:
        specs["check_" + name] = ("face", {"targets": {name: 1.0}})

    shapes = {}
    subject = Subject(basemesh, base, rig, base_proxies)
    for name, (group, spec) in specs.items():
        if "macros" in spec:
            offsets = macro_offsets(base, spec["macros"])
        elif "sculpt" in spec:
            offsets = sculpt_offsets(subject, spec["sculpt"])
        else:
            offsets = target_offsets(basemesh, spec["targets"])
        offsets[:, 2] -= (base + offsets)[body, 2].min() - sole
        set_coords(basemesh.data, base + offsets)
        fit()
        shapes[name] = {
            "group": group,
            "body": offsets,
            "proxies": {n: coords(p.data) - base_proxies[n] for n, p in proxies.items()},
            "bones": {b: head - base_bones[b] for b, head in bone_heads(rig).items()},
        }
    set_coords(basemesh.data, base)
    fit()
    return shapes, body


def check_cranium(basemesh, rig, body, shapes):
    """Fails the build when a face shape moves the cranium by more than
    CRANIUM_TOLERANCE."""
    base = coords(basemesh.data)
    head_group = basemesh.vertex_groups["head"].index
    head = numpy.array([any(g.group == head_group and g.weight >= 0.5 for g in vertex.groups)
                        for vertex in basemesh.data.vertices]) & body
    crown = base[head, 2].max()
    joint = rig.data.bones["head"].head_local
    # Blender's front is -Y, so "behind" is +Y.
    cranium = head & ((base[:, 2] >= crown - CRANIUM_TOP) | (base[:, 1] >= joint.y + CRANIUM_BEHIND))
    worst = 0.0
    broken = []
    for name, shape in shapes.items():
        if shape["group"] != "face":
            continue
        moved = float(numpy.linalg.norm(shape["body"][cranium], axis=1).max())
        worst = max(worst, moved)
        if moved > CRANIUM_TOLERANCE:
            broken.append(f"{name} moves the cranium by {moved * 1000:.1f} mm")
    if broken:
        sys.exit("build_base_body.py: face shapes may not move the cranium by more than "
                 f"{CRANIUM_TOLERANCE * 1000:.0f} mm:\n  " + "\n  ".join(broken))
    print(f"build_base_body: {int(cranium.sum())} cranium vertices; the face shapes move them "
          f"by at most {worst * 1000:.2f} mm")


def add_shape_keys(parts, shapes):
    """Adds every slider shape to every part as a shape key. The body and the
    underwear take the full mesh's offsets through "source_index"."""
    for part_name, obj in parts.items():
        mesh = obj.data
        if part_name in ("Body", "Underwear"):
            source = numpy.empty(len(mesh.vertices), dtype=numpy.int64)
            mesh.attributes["source_index"].data.foreach_get("value", source)
        base = coords(mesh)
        obj.shape_key_add(name="Basis", from_mix=False)
        for name, shape in shapes.items():
            if part_name in ("Body", "Underwear"):
                offsets = shape["body"][source]
            else:
                offsets = shape["proxies"][part_name]
            key = obj.shape_key_add(name=name, from_mix=False)
            key.data.foreach_set("co", (base + offsets).astype(numpy.float32).ravel())
        mesh.shape_keys.use_relative = True
    for obj in parts.values():
        if "source_index" in obj.data.attributes:
            obj.data.attributes.remove(obj.data.attributes["source_index"])


def fit_head(basemesh, rig, body, brows, shapes):
    """Each shape's effect on the cranium as a uniform scale about the head
    joint and an offset (see HEAD_FIT_EPSILON): {"scale": s, "offset": t}
    where a cranium point p moves by s (p - joint) + t beyond the head
    joint's own offset, in Blender's axes. Prints the worst residual."""
    base = coords(basemesh.data)
    head_group = basemesh.vertex_groups["head"].index
    ears = in_group(basemesh, "ears")
    head = numpy.array([any(g.group == head_group and g.weight >= 0.5 for g in vertex.groups)
                        for vertex in basemesh.data.vertices]) & body & ~ears
    joint = numpy.array(rig.data.bones["head"].head_local)
    ear_bottom = base[ears & body, 2].min()
    cranium = head & ((base[:, 2] > brows[:, 2].max() + HEAD_FIT_ABOVE_BROWS) | ((base[:, 1] >= joint[1]) & (base[:, 2] > ear_bottom)))
    relative = base[cranium] - joint
    system = numpy.zeros((len(relative) * 3, 4))
    system[:, 0] = relative.ravel()
    for axis in range(3):
        system[axis::3, 1 + axis] = 1.0
    fits = {}
    worst = (0.0, "")
    for name, shape in shapes.items():
        moved = shape["body"][cranium] - shape["bones"]["head"]
        solution = numpy.linalg.lstsq(system, moved.ravel(), rcond=None)[0]
        residual = float(numpy.linalg.norm((moved.ravel() - system @ solution).reshape(-1, 3), axis=1).max())
        if abs(solution[0]) >= HEAD_FIT_EPSILON or numpy.linalg.norm(solution[1:]) >= HEAD_FIT_EPSILON:
            fits[name] = {"scale": float(solution[0]), "offset": solution[1:]}
            worst = max(worst, (residual, name))
    print(f"build_base_body: {int(cranium.sum())} cranium vertices for the head fit; the worst residual is "
          f"{worst[0] * 1000:.1f} mm ({worst[1]})")
    return fits


def write_manifest(path, shapes, head_fits):
    """blend_shapes.json: each shape's group, its bone joint offsets and its
    head fit (fit_head()), in glTF's axes (Y up, +Z forward) and metres."""
    manifest = {}
    for name, shape in shapes.items():
        bones = {}
        for bone, (x, y, z) in sorted(shape["bones"].items()):
            if math.sqrt(x * x + y * y + z * z) >= BONE_EPSILON:
                bones[bone] = [round(float(v), 4) + 0.0 for v in (x, z, -y)]
        manifest[name] = {"group": shape["group"], "bones": bones}
        if name in head_fits:
            x, y, z = head_fits[name]["offset"]
            manifest[name]["head"] = {"scale": round(head_fits[name]["scale"], 5) + 0.0,
                                      "offset": [round(float(v), 5) + 0.0 for v in (x, z, -y)]}
    lines = []
    for name, shape in manifest.items():
        bones = ",\n".join(f'\t\t\t\t"{bone}": {json.dumps(offset)}' for bone, offset in shape["bones"].items())
        head = f',\n\t\t\t"head": {json.dumps(shape["head"])}' if "head" in shape else ""
        lines.append(f'\t\t"{name}": {{\n\t\t\t"group": "{shape["group"]}",\n\t\t\t"bones": {{'
                     + (f"\n{bones}\n\t\t\t}}" if bones else "}") + head + "\n\t\t}")
    with open(path, "w") as out:
        out.write('{\n\t"_comment": "Generated by tools/blender/build_base_body.py; do not edit.",\n'
                  '\t"shapes": {\n' + ",\n".join(lines) + "\n\t}\n}\n")
    with open(path) as written:
        json.load(written)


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


def body_zones(body, rig, brows):
    """Each vertex's zone index (ZONES) on the finished body mesh. [brows] is
    the eyebrows' vertices."""
    names = list(ZONES)
    group_zone = {}
    for group in body.vertex_groups:
        for zone, bones in ZONES.items():
            if group.name in bones:
                group_zone[group.index] = names.index(zone)
    ears_group = body.vertex_groups["ears"].index
    base = coords(body.data)
    ears = numpy.array([any(g.group == ears_group and g.weight > 0.5 for g in vertex.groups)
                        for vertex in body.data.vertices])
    # Blender's front is -Y: the face lies in front of the ears' front edge.
    ear_front = base[ears, 1].min()
    face_top = brows[:, 2].max() + FACE_ABOVE_BROWS
    zones = numpy.zeros(len(base), dtype=numpy.int64)
    for i, vertex in enumerate(body.data.vertices):
        totals = numpy.zeros(len(names))
        for element in vertex.groups:
            if element.group in group_zone:
                totals[group_zone[element.group]] += element.weight
        zones[i] = int(numpy.argmax(totals)) if totals.max() > 0.0 else names.index("torso")
    head = zones == names.index("head")
    zones[head & (base[:, 1] < ear_front) & (base[:, 2] < face_top)] = names.index("face")
    zones[head & ears] = names.index("ears")
    for side, sign in (("l", 1.0), ("r", -1.0)):
        shoulder = numpy.array(rig.data.bones[f"upperarm_{side}"].head_local)
        elbow = numpy.array(rig.data.bones[f"lowerarm_{side}"].head_local)
        share = (base - shoulder) @ (elbow - shoulder) / float((elbow - shoulder) @ (elbow - shoulder))
        arm = (zones == names.index("upper_arms")) & (base[:, 0] * sign > 0.0)
        zones[arm & (share < SHOULDER_SHARE)] = names.index("shoulders")
    return zones


def write_zones(path):
    """zones.json: the zone names in index order and the alpha's levels."""
    with open(path, "w") as out:
        out.write('{\n\t"_comment": "Generated by tools/blender/build_base_body.py; do not edit.",\n'
                  f'\t"levels": {ZONE_LEVELS},\n'
                  '\t"zones": [' + ", ".join(f'"{name}"' for name in ZONES) + ']\n}\n')


def bake_vertex_ao(obj, zones):
    """Writes ambient occlusion, 1 open to 0 enclosed, into the mesh's
    "Color" attribute, from rays cast against the mesh itself, and each
    vertex's zone index ([zones]) into its alpha."""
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
        attribute.data[i].color = (value, value, value, (zones[i] + 0.5) / ZONE_LEVELS)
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


def iris_mask(rgb):
    """Where the irises are, 0..1, from an eye texture: they are the
    saturated part of it; the whites are near grey and the pupils near black.
    The box mean closes the dark streaks in the iris and softens the edge."""
    saturation = (rgb.max(-1) - rgb.min(-1)) / numpy.maximum(rgb.max(-1), 1e-4)
    low, high = IRIS_SATURATION
    mask = numpy.clip((box_mean(saturation, IRIS_MASK_RADIUS) - low) / (high - low), 0.0, 1.0)
    return mask * mask * (3.0 - 2.0 * mask)


def grey_irises(rgba, mask):
    """Makes the irises grey, keeping their light and dark, with their mean
    brightness at IRIS_BRIGHTNESS."""
    luminance = rgba[..., :3] @ numpy.array([0.299, 0.587, 0.114], dtype=numpy.float32)
    grey = numpy.clip(luminance * IRIS_BRIGHTNESS / luminance[mask > 0.5].mean(), 0.0, 1.0)
    out = rgba.copy()
    out[..., :3] += (grey[..., None] - rgba[..., :3]) * mask[..., None]
    return out


def write_textures(out_dir):
    skins = [load_rgba(asset_path(path), SKIN_SIZE) for path in SKIN_TEXTURES]
    skin = sum(skins) / len(skins)
    skin[..., 3] = 1.0
    write_png(os.path.join(out_dir, "skin_albedo.png"), stylise(skin, "skin"))

    eyes = load_rgba(asset_path(EYE_TEXTURE), 512)
    eyes[..., 3] = 1.0
    mask = iris_mask(eyes[..., :3])
    write_png(os.path.join(out_dir, "eyes_albedo.png"), grey_irises(stylise(eyes, "eyes"), mask))
    mask_rgba = numpy.ones_like(eyes)
    mask_rgba[..., :3] = mask[..., None]
    write_png(os.path.join(out_dir, "eyes_iris_mask.png"), mask_rgba)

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
        export_morph=True,
        export_morph_normal=True,
        export_morph_tangent=False,
        export_morph_animation=False,
        export_try_sparse_sk=True,
        export_animations=False,
        export_materials="EXPORT",
        export_image_format="NONE",
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_tangents=False,
        export_extras=False,
    )
    fill_sparse_byte_offsets(path)


def fill_sparse_byte_offsets(path):
    """Writes "byteOffset": 0 into every sparse accessor's indices and values
    in the GLB at path. glTF makes the field optional (default 0) and Blender
    leaves it out, but VTK's glTF loader (VTK 9.5, used by the f3d thumbnailer
    in file managers) rejects such accessors and drops them, which shifts every
    later accessor index and crashes it. Godot reads the file the same either
    way."""
    with open(path, "rb") as f:
        data = f.read()
    magic, version, _ = struct.unpack_from("<4sII", data, 0)
    json_length, json_kind = struct.unpack_from("<I4s", data, 12)
    if magic != b"glTF" or version != 2 or json_kind != b"JSON":
        sys.exit(f"build_base_body.py: {path} is not a glTF 2.0 binary")
    gltf = json.loads(data[20:20 + json_length])
    other_chunks = data[20 + json_length:]

    for accessor in gltf.get("accessors", []):
        sparse = accessor.get("sparse")
        if sparse:
            sparse["indices"].setdefault("byteOffset", 0)
            sparse["values"].setdefault("byteOffset", 0)

    text = json.dumps(gltf, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)  # GLB pads the JSON chunk with spaces
    header = struct.pack("<4sII", b"glTF", 2, 20 + len(text) + len(other_chunks))
    with open(path, "wb") as f:
        f.write(header + struct.pack("<I4s", len(text), b"JSON") + text + other_chunks)


# The files the body is made of, in the output directory.
FILES = ("base_body.glb", "blend_shapes.json", "zones.json", "skin_albedo.png", "eyes_albedo.png",
         "eyes_iris_mask.png", "eyebrows_albedo.png", "eyelashes_albedo.png")
ASSET_ID = "base_body"


def main():
    args = parse_args()
    out_dir = os.path.abspath(args.out)
    manifest = None
    if out_dir == DEFAULT_OUT:
        manifest = asset_manifest.Manifest()
        owned = {ASSET_ID: [asset_manifest.res_path(os.path.join(out_dir, name)) for name in FILES]}
        if not manifest.select("build_base_body.py", owned, args):
            return
    elif args.only and args.only != [ASSET_ID]:
        sys.exit(f"build_base_body.py: no asset \"{args.only[0]}\" (expected {ASSET_ID})")
    os.makedirs(out_dir, exist_ok=True)

    bpy.ops.wm.read_homefile(use_empty=True)
    basemesh, rig, proxies = build_human()
    if rig.matrix_world != rig.matrix_world.Identity(4):
        sys.exit("build_base_body.py: the rig is expected at the origin, unrotated")
    shapes, body = sample_shapes(basemesh, rig, proxies, args.check_face_target)
    check_cranium(basemesh, rig, body, shapes)
    head_fits = fit_head(basemesh, rig, body, coords(proxies["Eyebrows"].data), shapes)

    finish_body(basemesh)
    parts = dict(proxies, Body=basemesh)
    rig.name = rig.data.name = "Armature"
    bake_vertex_ao(parts["Body"], body_zones(parts["Body"], rig, coords(proxies["Eyebrows"].data)))
    parts["Underwear"] = make_underwear(rig, parts["Body"])
    assign_materials(parts)
    add_shape_keys(parts, shapes)

    # Exported facing +Z (glTF's front), with the feet at y = 0.
    export_glb(os.path.join(out_dir, "base_body.glb"), rig, parts)
    write_manifest(os.path.join(out_dir, "blend_shapes.json"), shapes, head_fits)
    write_zones(os.path.join(out_dir, "zones.json"))
    write_textures(out_dir)
    if manifest is not None:
        manifest.record(owned[ASSET_ID], asset_manifest.tool_path(__file__))

    top = max((rig.matrix_world @ v.co).z for v in parts["Body"].data.vertices)
    print(f"build_base_body: {len(parts['Body'].data.vertices)} body vertices, "
          f"{len(rig.data.bones)} bones, {len(shapes)} blend shapes, {top:.3f} m tall; wrote {out_dir}")


if __name__ == "__main__":
    main()

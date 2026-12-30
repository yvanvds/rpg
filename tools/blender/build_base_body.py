"""Builds the player's base body (docs/design/player-character.md and
docs/design/art-direction.md).

    tools/blender/run.sh tools/blender/build_base_body.py [--only base_body] [--force] [--out DIR]

Creates a neutral MPFB human with lightly stylised proportions, on MPFB's
game-engine rig, with low-poly eyes, eyebrows and eyelashes, and writes to
assets/characters/base_body/ (or DIR). Underwear is worn, as gear is
(tools/blender/build_underwear.py, #299); the body under it is plain (PLAIN below).

- base_body.glb: the skinned meshes Body, Eyes, Eyebrows,
  Eyelashes and Mouth (teeth, gums, tongue and a dark lining) on the 53-bone rig, at 1 unit
  = 1 m, facing +Z. The eyes have two bones and a skin of their own on top of
  it, eye_l and eye_r under the head, so they can turn (add_eye_bones()); the
  other meshes' skin does not name them, so gear and hair skinned to the 53
  bones still fit. It carries no
  textures; Godot gives each surface a painterly material
  (assets/characters/base_body/*.tres, see the .glb.import file). The Body
  carries a per-vertex ambient-occlusion term in their vertex colour,
  which the skin shader paints in, and their body zone in its alpha (see
  ZONES below), so the game can hide the zones a gear piece covers.
  Every mesh carries the slider blend shapes (BODY_SLIDERS, FACE_SLIDERS and
  the race extras' RACE_SHAPES below; data/characters/sliders.json maps the
  game's sliders onto them),
  stored as sparse accessors (see fill_sparse_byte_offsets()), and all but
  the Eyes the expression shapes (EXPRESSIONS below), which
  no slider drives.
- zones.json: the body zones' names, in the order of their index, and how
  the alpha holds the index.
- blend_shapes.json: the blend shapes' manifest: each one's group (body,
  face or expression), how far it moves each bone's joint, which the mesh cannot carry
  (see CharacterAppearance in scripts/characters/), and how it scales and
  moves the cranium, which a helmet follows (fit_head()); and, for a slider
  shape that opens the eyes further or less far, by how much, which a blink
  follows ("lids", fit_lids()).
- eyes_albedo.png (stylised: see stylise() below), eyebrows_albedo.png and
  eyelashes_albedo.png. The eyes' irises are grey, so the eye shader can
  colour them. The skin's textures are an asset of their own
  (tools/blender/build_skin.py).
- mouth_albedo.png: the plain colours of the teeth, the gums and the tongue.
- eyes_iris_mask.png: white on the irises, black elsewhere (see
  iris_mask() below); the eye shader multiplies the iris by the character's
  eye colour through it.

The body is one asset, "base_body" (tools/asset_manifest.json,
docs/design/assets.md): a run builds it only when one of its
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
and the CC0 MakeHuman system assets pack (eyes, eyebrows, eyelashes, teeth,
tongue, skins);
see docs/design/tech.md.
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
from mathutils import Quaternion, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_manifest  # noqa: E402
import glb_quantize  # noqa: E402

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
TEETH = "teeth/teeth_base/teeth_base.mhclo"
TONGUE = "tongue/tongue01/tongue01.mhclo"
# What build_human() puts on the body, by the name the shapes are kept under.
# The teeth and the tongue are sampled whole and become one part, "Mouth"
# (make_mouth()).
PROXIES = {"Eyes": EYES, "Eyebrows": EYEBROWS, "Eyelashes": EYELASHES, "Teeth": TEETH, "Tongue": TONGUE}
MOUTH_PROXIES = ("Teeth", "Tongue")
EYE_TEXTURE = "eyes/materials/brownlight_eye.png"

# Where the body is plain, under its underwear (make_plain()): what MakeHuman models within
# this radius of these points (metres, Blender's axes, on the neutral body) is smoothed away, in
# every shape. build_skin.py does the same to the skin's textures.
PLAIN = [((0.106, -0.156, 1.317), 0.027), ((-0.106, -0.156, 1.317), 0.027), ((0.0, -0.02, 0.862), 0.032)]

# Ambient occlusion per vertex: rays per vertex and how far they look.
AO_RAYS = 64
AO_DISTANCE = 0.12

# The filter that simplifies the photo of the eyes (stylise()).
KUWAHARA_RADIUS = 5
COLOUR_BANDS = 8
BAND_SOFTNESS = 0.6
SATURATION = 0.9

# The iris mask (iris_mask()): the eye texture's saturation, averaged over a
# (2r+1)² box, rises from IRIS_SATURATION[0] (whites: 0) to
# IRIS_SATURATION[1] (iris: 1). The irises are made grey, with their mean
# brightness at IRIS_BRIGHTNESS, so an eye colour multiplies a light iris.
IRIS_MASK_RADIUS = 6
IRIS_SATURATION = (0.28, 0.42)
IRIS_BRIGHTNESS = 0.8

# --- Body zones -----------------------------------------------------------------
#
# The body is split into zones that a gear piece can hide (docs/design/gear.md):
# each Body vertex carries its zone's index i in its vertex
# colour's alpha, as (i + 0.5) / ZONE_LEVELS; an alpha of 1 (the eyes, brows and
# lashes, which have no vertex colour) is no zone. A vertex's zone is the one
# whose bones carry most of its weight. The head bone's vertices are split three
# ways: MPFB's "ears" group is "ears"; in front of the ears and below
# FACE_ABOVE_BROWS over the top of the eyebrows is "face"; the rest (the
# cranium, the back of the head and the jaw behind the ears) is "head". The head
# bone also carries the underside of the jaw and the throat, almost down to the
# collar: what lies under the jaw line (under_jaw()) is "neck", so a helm that
# hides the head leaves the throat (#402). The hips
# stay apart from the torso, so a chest piece that stops at the hip can hide the
# torso alone. The upper arm's vertices within SHOULDER_SHARE of the way from
# the shoulder joint to the elbow are "shoulders", the rest "upper_arms": a
# short sleeve hides the shoulders, so the arm cannot show through the sleeve or
# the armpit when it comes down from the rest pose.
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
# The jaw line runs from this far above the chin's lowest point to this far under
# the ears' bottom at their front edge, and level behind it (metres). The chin is
# within CHIN_DEPTH of the foremost point of the lower face.
JAW_ABOVE_CHIN = 0.012
JAW_BELOW_EARS = 0.003
CHIN_DEPTH = 0.03
SHOULDER_SHARE = 0.36

# Material (surface) names; the Godot import maps each to a .tres material.
MATERIALS = {
    "Body": "body_skin",
    "Eyes": "eyes",
    "Eyebrows": "eyebrows",
    "Eyelashes": "eyelashes",
    "Mouth": "mouth",
}

# The inside of the mouth (make_mouth()): how much of the teeth's 7,120
# triangles is kept; how far down (metres) the teeth and the tongue are set, so
# the upper teeth show under the lip of an open mouth; how far forward, up to
# behind the lips (bring_forward()): MOUTH_FORWARD where the rows meet, and from
# MOUTH_STRAIGHT above and below that MOUTH_LEAN less for each metre further, as
# the lips come closer to the gums than to the teeth; the plain colours of
# mouth_albedo.png (sRGB), a square each, in the order in which mouth.tres gives
# each its roughness (a gradient, #340); what tells gums from teeth in
# MakeHuman's teeth texture (its saturation); and the light in the mouth, painted
# in the vertex colour as the occlusion is: 1 at the front teeth, MOUTH_DARKEST
# from MOUTH_DEPTH (metres) behind them.
TEETH_KEEP = 0.45
MOUTH_SET_DOWN = 0.003
MOUTH_FORWARD = 0.003
MOUTH_STRAIGHT = 0.004
MOUTH_LEAN = 0.4
# The roots of the lower gum, which nobody sees, reach through the chin of a face
# with a short one: what is further than this (metres) under where the rows meet
# keeps this share of the rest of its depth.
MOUTH_ROOTS = 0.013
MOUTH_ROOTS_KEEP = 0.4
# What of the teeth and of the inside of the lips lies face to face (metres): this
# far to each side and above and below where the rows meet, and this deep. The
# teeth go with the lips there as a slider moves them (follow_lips()).
MOUTH_FACING = (0.012, 0.012, 0.007)
MOUTH_COLOURS = {"teeth": (0.90, 0.85, 0.75), "gums": (0.48, 0.21, 0.20), "tongue": (0.62, 0.29, 0.28)}
MOUTH_SWATCH = 16
GUM_SATURATION = 0.3
MOUTH_DEPTH = 0.022
MOUTH_DARKEST = 0.15
# The lining (make_lining()): the inside of the lips and cheeks is skin, bright red
# and lit as skin, so the mouth has a dark one in front of it: how far in front
# (metres), how far back from the lips it goes, and how far from the edge of the
# lips it is as dark as it gets, and how dark: not quite as the back of the mouth,
# or the space before the teeth looks like a missing tooth.
LINING_LIFT = 0.0004
LINING_DEPTH = 0.085
LINING_FADE = 0.007
LINING_DARKEST = 0.25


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
    # The gnome's build (#384): a pear on short, stubby legs, with narrow, sloping shoulders over a
    # round belly, plump arms, and large hands and feet. The dwarf's is a wedge, broad at the top.
    # How small a gnome is, and how large its head, is not here: races.json scales the whole body and the head.
    "gnome_build": ("body", {"targets": {
        "measure-shoulder-dist-decr": 0.7,
        "torso-scale-depth-incr": 0.5,
        "torso-scale-horiz-incr": 0.6,
        "torso-vshape-decr": 0.8,
        "measure-waist-circ-incr": 1.7,
        "measure-hips-circ-incr": 0.6,
        "stomach-pregnant-incr": 0.7,
        "l-upperarm-fat-incr": 0.9, "r-upperarm-fat-incr": 0.9,
        "l-lowerarm-fat-incr": 0.9, "r-lowerarm-fat-incr": 0.9,
        "l-upperleg-fat-incr": 0.9, "r-upperleg-fat-incr": 0.9,
        "l-lowerleg-fat-incr": 1.0, "r-lowerleg-fat-incr": 1.0,
        "l-lowerleg-scale-horiz-incr": 0.8, "r-lowerleg-scale-horiz-incr": 0.8,
        "l-lowerleg-scale-depth-incr": 0.6, "r-lowerleg-scale-depth-incr": 0.6,
        "upperlegs-height-decr": 1.9,
        "lowerlegs-height-decr": 1.8,
        "l-hand-scale-incr": 1.2, "r-hand-scale-incr": 1.2,
        "l-hand-fingers-diameter-incr": 0.8, "r-hand-fingers-diameter-incr": 0.8,
        "l-foot-scale-incr": 1.0, "r-foot-scale-incr": 1.0,
        "l-foot-scale-horiz-incr": 0.5, "r-foot-scale-horiz-incr": 0.5,
        # A grown-up's face, and not a child's.
        "head-age-incr": 0.8,
        "head-round": 0.4,
        "l-cheek-bones-incr": 0.6, "r-cheek-bones-incr": 0.6,
        "chin-prominent-incr": 0.7,
        "chin-width-incr": 0.4,
    }}),
    "gnome_nose": ("face", {"targets": {
        "nose-volume-incr": 1.4,
        "nose-point-width-incr": 1.4,
        "nose-scale-horiz-incr": 1.2,
        "nose-scale-depth-incr": 1.6,
        "nose-scale-vert-incr": 0.7,
        "nose-hump-incr": 0.6,
    }, "sculpt": "nose_bulb"}),
    "gnome_ears": ("face", sculpt("ear_round")),
    # The goblin's (#384): wiry, with long arms and long fingers, the head held forward.
    "goblin_build": ("body", {"targets": {
        "measure-shoulder-dist-decr": 0.35,
        "torso-scale-horiz-decr": 0.4,
        "torso-scale-depth-decr": 0.2,
        "measure-waist-circ-decr": 0.5,
        "measure-upperarm-length-incr": 1.0, "measure-lowerarm-length-incr": 1.4,
        "l-upperarm-scale-vert-decr": 0.5, "r-upperarm-scale-vert-decr": 0.5,
        "l-upperarm-scale-depth-decr": 0.5, "r-upperarm-scale-depth-decr": 0.5,
        "l-upperleg-scale-horiz-decr": 0.6, "r-upperleg-scale-horiz-decr": 0.6,
        "l-upperleg-scale-depth-decr": 0.5, "r-upperleg-scale-depth-decr": 0.5,
        "l-lowerleg-scale-horiz-decr": 0.5, "r-lowerleg-scale-horiz-decr": 0.5,
        "upperlegs-height-decr": 0.5,
        "lowerlegs-height-decr": 0.2,
        "l-hand-scale-incr": 0.6, "r-hand-scale-incr": 0.6,
        "l-hand-fingers-length-incr": 0.8, "r-hand-fingers-length-incr": 0.8,
        "l-foot-scale-depth-incr": 0.7, "r-foot-scale-depth-incr": 0.7,
        "neck-scale-horiz-decr": 0.3,
        "neck-trans-forward": 0.6,
        "head-invertedtriangular": 0.8,
        "l-eye-scale-incr": 0.8, "r-eye-scale-incr": 0.8,
        "mouth-scale-horiz-incr": 0.8,
        "chin-prominent-incr": 0.6,
        "chin-height-incr": 0.2,
    }}),
    "goblin_nose": ("face", {"targets": {
        "nose-scale-depth-incr": 2.2,
        "nose-scale-vert-incr": 1.4,
        "nose-hump-incr": 1.4,
        "nose-point-down": 1.5,
        "nose-point-width-decr": 0.8,
    }}),
    "goblin_ears": ("face", sculpt("ear_wing")),
    "goblin_ear_lift": ("face", sculpt("ear_lift")),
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

# The gnome's and the goblin's ears turn out from the head, about the upright through the middle
# of where they join it, by so many degrees, and then grow. An ear vertex's share goes from 0
# there to 1 WING_ROOT_FALLOFF away. "out" is how far (metres) the back edge, which is now the
# outer one, goes further out than the front; "up" and "back" what it goes up and back as it
# does; "grows" is the scale of the whole ear, and "point" how much of its height the
# outer edge loses to a point at WING_TIP of the ear's height.
WING_ROOT_FALLOFF = 0.012
WING_TIP = 0.7
EAR_ROUND = {"degrees": 38.0, "grows": 1.55, "out": 0.012, "up": 0.0, "back": 0.0, "point": 0.0}
EAR_WING = {"degrees": 62.0, "grows": 1.75, "out": 0.115, "up": -0.085, "back": 0.035, "point": 0.95}
# How far (metres) the tips of the goblin's go up with "goblin_ear_lift".
EAR_LIFT = 0.07

# The ball at the end of the gnome's nose: the skin within about BULB_RADIUS of a point BULB_IN behind the tip goes out from
# that point by up to BULB_OUT (metres).
BULB_RADIUS = 0.014
BULB_IN = 0.011
BULB_OUT = 0.010

# The brow sculpt pushes the body's face forward and down around the brow
# line (the eyebrows' vertices), falling off with the distance d from it as
# exp(-(d / BROW_FALLOFF)^2), so the ridge is smooth and runs on across the
# bridge of the nose. Metres, at full weight.
BROW_FALLOFF = 0.014
BROW_FORWARD = 0.016
BROW_DOWN = 0.005

# --- Expressions ---------------------------------------------------------------
#
# The shapes that move a face (#285; docs/design/player-character.md, "Faces that
# move"): no slider drives them, and CharacterFace (scripts/characters/) mixes them
# into moods. Each is MakeHuman's expression units with weights ({"units": ...}:
# MPFB's targets/expression/units/, CC0 as all its targets, one for each of the
# three ethnic macros, mixed as MACROS mixes those), and may add MPFB targets
# ({"targets": ...}) and a scripted sculpt ({"sculpt": name}). They go in the
# mesh as "ex_<name>", in the group "expression". Weights here say how far a shape
# goes at 1.
EXPRESSION_PREFIX = "ex_"
# The bones the eyes turn on (add_eye_bones()), left and right. Nothing worn uses them.
EYE_BONES = ("eye_l", "eye_r")


def units(sculpt=None, targets=None, keep_fold=False, **weights):
    spec = {"units": {name.replace("_", "-"): weight for name, weight in weights.items()}}
    if sculpt:
        spec["sculpt"] = sculpt
    if targets:
        spec["targets"] = targets
    if keep_fold:
        spec["keep_fold"] = True  # see LIP_FOLD
    return spec


EXPRESSIONS = {
    # The lids. The upper lid does the closing, down to the lower lid.
    "blink_l": units(eye_left_closure=1.0),
    "blink_r": units(eye_right_closure=1.0),
    "lids_narrow": units(eye_left_slit=1.0, eye_right_slit=1.0),
    "lids_wide": units(eye_left_opened_up=1.0, eye_right_opened_up=1.0),
    # The brows.
    "brow_up_l": units(eyebrows_left_up=1.1, eyebrows_left_extern_up=0.7),
    "brow_up_r": units(eyebrows_right_up=1.1, eyebrows_right_extern_up=0.7),
    "brow_down": {"targets": {"eyebrows-trans-down": 0.6}},
    # The inner ends up (worry), and down and together (anger).
    "brow_worry": units(eyebrows_left_inner_up=1.3, eyebrows_right_inner_up=1.3, sculpt="brows_together_little"),
    "brow_anger": units(eyebrows_left_down=0.9, eyebrows_right_down=0.9, nose_compression=1.0,
                        sculpt="brows_together"),
    # The mouth.
    "smile": units(mouth_corner_puller=1.0),
    "frown": units(mouth_depression=1.0),
    "mouth_open": units(keep_fold=True, mouth_open=0.55, mouth_elevation=0.45),
    "lips_press": units(mouth_compression=0.7, mouth_depression=0.5),
    "lips_part": units(mouth_parling=0.9, mouth_depression_retraction=0.25),
    "lips_round": units(mouth_pursing=0.8, mouth_protusion=0.2),
    "lips_wide": units(mouth_retraction=1.0),
    # What makes a smile and an anger believable.
    "cheeks_up": {"sculpt": "cheeks"},
    "nose_wrinkle": units(nose_left_elevation=1.0, nose_right_elevation=1.0, nose_compression=1.0),
}
# The "brows together" sculpts: the inner ends of the brows move this far
# (metres) towards the middle, fading out over BROW_KNIT_WIDTH to the side.
BROW_KNIT = 0.005
BROW_KNIT_LITTLE = 0.002
BROW_KNIT_WIDTH = 0.022
# The "cheeks" sculpt: the cheek below each eye, CHEEK_AT (metres: to the side of
# the eyeball's middle, and below it), swells out and up by CHEEK_MOVE (to the
# side, forward, up), fading with the distance as exp(-(d / CHEEK_FALLOFF)^2).
CHEEK_AT = (0.010, 0.032)
CHEEK_MOVE = (0.0015, 0.0035, 0.004)
CHEEK_FALLOFF = 0.015
# The inside of the upper lip, high up where it turns over to the gum: the lowest and the
# highest corner of a box round it (metres, Blender's axes, on the neutral body). MakeHuman's
# open mouth moves two rows of points there down past the row under them, which stays, by up
# to 7.5 mm. On many faces that fold came out under the lip, as a lump before the teeth
# (#345), so what goes down there stays (keep_lip_fold()).
LIP_FOLD = ((-0.0178, -0.156, 1.6165), (0.0178, -0.145, 1.6283))
# The lids' fit (fit_lids()): a vertex is on the upper lid's edge when the blink
# moves it at least LID_EDGE of the most it moves any, and on what the lid comes
# down on when it moves it by no more than LID_STILL (metres). A change of the
# opening below LID_EPSILON (a share of it) is left out of the manifest.
LID_EDGE = 0.45
LID_STILL = 0.0002
LID_EPSILON = 0.005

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
                 "(docs/design/tech.md)")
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
    for name, relative in PROXIES.items():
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
    return file_offsets(basemesh, {target_path(name): weight for name, weight in spec.items()})


def unit_offsets(basemesh, spec):
    """The vertex offsets of MakeHuman's expression units with weights, each
    the mix of its three ethnic versions that MACROS asks for."""
    folder = os.path.join(mpfb("locationservice").LocationService.get_mpfb_data("targets"), "expression", "units")
    total = sum(MACROS["race"].values())
    files = {}
    for name, weight in spec.items():
        for race, share in MACROS["race"].items():
            path = os.path.join(folder, race, f"{name}.target.gz")
            if not os.path.isfile(path):
                sys.exit(f"build_base_body.py: MPFB has no expression unit '{name}' ({path})")
            files[path] = weight * share / total
    return file_offsets(basemesh, files)


def keep_lip_fold(base, body, offsets):
    """Takes out of an expression's [offsets] what moves the inside of the upper lip
    of the [body] down (LIP_FOLD)."""
    low, high = LIP_FOLD
    fold = body & ((base > low) & (base < high)).all(axis=1)
    offsets[fold & (offsets[:, 2] < 0.0)] = 0.0


def file_offsets(basemesh, files):
    """The summed vertex offsets of the target [files] (path -> weight), on the
    full mesh."""
    targets = mpfb("targetservice").TargetService
    base = coords(basemesh.data)
    offsets = numpy.zeros_like(base)
    for path, weight in files.items():
        key = targets.load_target(basemesh, path, weight=1.0)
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
    top; how far (metres) each vertex is from where the ear joins the head, and the middle of
    that."""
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
            "distance": distance,
            "root_middle": roots.mean(axis=0),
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


def outer_share(ear):
    """How far out each vertex of the [ear] is once it is turned out: 0 at the front, 1 at the back edge."""
    y = ear["points"][:, 1]
    return numpy.clip((y - y.min()) / (y.max() - y.min()), 0.0, 1.0)


def turned_ears(subject, offsets, shape):
    """The ears turned out from the head and grown (WING_ROOT_FALLOFF)."""
    angle = math.radians(shape["degrees"])
    for ear in subject.ears:
        points, side = ear["points"], ear["side"]
        share = smoothstep(numpy.clip(ear["distance"] / WING_ROOT_FALLOFF, 0.0, 1.0))
        relative = (points - ear["root_middle"]) * shape["grows"]
        across = relative[:, 0] * side
        out = across * math.cos(angle) + relative[:, 1] * math.sin(angle)
        back = relative[:, 1] * math.cos(angle) - across * math.sin(angle)
        far = outer_share(ear)
        low, high = relative[:, 2].min(), relative[:, 2].max()
        tip = low + WING_TIP * (high - low)
        height = tip + (relative[:, 2] - tip) * (1.0 - shape["point"] * far ** 2.2)
        moved = numpy.stack([side * (out + shape["out"] * far ** 1.3), back + shape["back"] * far ** 1.5,
                             height + shape["up"] * far ** 1.5], axis=1)
        offsets[ear["indices"]] += (ear["root_middle"] + moved - points) * share[:, None]


def sculpt_ear_lift(subject, offsets):
    """The tips of the turned-out ears go up."""
    for ear in subject.ears:
        share = smoothstep(numpy.clip(ear["distance"] / WING_ROOT_FALLOFF, 0.0, 1.0))
        offsets[ear["indices"], 2] += EAR_LIFT * outer_share(ear) ** 1.5 * share


def sculpt_nose_bulb(subject, offsets):
    """A ball at the end of the nose."""
    base = subject.base
    middle = numpy.abs(base[:, 0]) < 0.004
    eyes = subject.proxies["Eyes"][:, 2].mean()
    face = numpy.nonzero(subject.body & middle & (base[:, 2] < eyes) & (base[:, 2] > eyes - 0.07))[0]
    tip = base[face[numpy.argmin(base[face, 1])]]
    centre = numpy.array([0.0, tip[1] + BULB_IN, tip[2]])
    away = base - centre
    distance = numpy.linalg.norm(away, axis=1)
    share = numpy.exp(-(numpy.clip(distance - BULB_IN, 0.0, None) / BULB_RADIUS) ** 2) * subject.body
    # Not the lip under it.
    share *= numpy.clip((base[:, 2] - (tip[2] - 0.016)) / 0.008, 0.0, 1.0)
    offsets += away / numpy.maximum(distance, 1e-6)[:, None] * (share * BULB_OUT)[:, None]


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


def knit_brows(subject, offsets, distance):
    """The inner ends of the brows, and the skin around them, [distance] towards
    the middle, less the further out, up and down they are."""
    base = subject.base
    brows = subject.proxies["Eyebrows"]
    inner = numpy.abs(brows[:, 0]).min()
    height = brows[numpy.abs(brows[:, 0]) < inner + 0.01, 2].mean()
    joint = subject.rig.data.bones["head"].head_local
    near = subject.body & (base[:, 1] < joint.y - 0.03)
    out = numpy.abs(base[:, 0])
    # From nothing in the middle to all of it at the brow's end.
    share = smoothstep(numpy.clip(out / inner, 0.0, 1.0)) \
        * numpy.exp(-(numpy.clip(out - inner, 0.0, None) / BROW_KNIT_WIDTH) ** 2) \
        * numpy.exp(-((base[:, 2] - height) / BROW_FALLOFF) ** 2) * near
    offsets[:, 0] -= numpy.sign(base[:, 0]) * share * distance


def sculpt_cheeks(subject, offsets):
    """The cheeks under the eyes, out and up, as a smile lifts them."""
    base = subject.base
    for bone, (centre, _) in eye_spheres(subject.proxies["Eyes"]).items():
        side = 1.0 if bone == EYE_BONES[0] else -1.0
        across = base[:, 0] - (centre[0] + side * CHEEK_AT[0])
        height = base[:, 2] - (centre[2] - CHEEK_AT[1])
        front = subject.body & (base[:, 1] < centre[1] + 0.02)
        share = numpy.exp(-(across ** 2 + height ** 2) / CHEEK_FALLOFF ** 2) * front
        offsets += share[:, None] * numpy.array([side * CHEEK_MOVE[0], -CHEEK_MOVE[1], CHEEK_MOVE[2]])


SCULPTS = {
    "cheeks": sculpt_cheeks,
    "brows_together": lambda subject, offsets: knit_brows(subject, offsets, BROW_KNIT),
    "brows_together_little": lambda subject, offsets: knit_brows(subject, offsets, BROW_KNIT_LITTLE),
    "ear_length": sculpt_ear_length,
    "ear_point": sculpt_ear_point,
    "ear_angle": sculpt_ear_angle,
    "ear_round": lambda subject, offsets: turned_ears(subject, offsets, EAR_ROUND),
    "ear_wing": lambda subject, offsets: turned_ears(subject, offsets, EAR_WING),
    "ear_lift": sculpt_ear_lift,
    "nose_bulb": sculpt_nose_bulb,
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
    for name, relative in PROXIES.items():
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
    rest_eyes = eye_spheres(base_proxies["Eyes"])
    tooth_islands = islands(proxies["Teeth"].data)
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
    specs.update({EXPRESSION_PREFIX + name: ("expression", spec) for name, spec in EXPRESSIONS.items()})
    for name in face_extra:
        specs["check_" + name] = ("face", {"targets": {name: 1.0}})

    shapes = {}
    subject = Subject(basemesh, base, rig, base_proxies)
    for name, (group, spec) in specs.items():
        offsets = numpy.zeros_like(base)
        if "macros" in spec:
            offsets = macro_offsets(base, spec["macros"])
        if "units" in spec:
            offsets += unit_offsets(basemesh, spec["units"])
        if "keep_fold" in spec:
            keep_lip_fold(base, body, offsets)
        if "targets" in spec:
            offsets += target_offsets(basemesh, spec["targets"])
        if "sculpt" in spec:
            offsets += sculpt_offsets(subject, spec["sculpt"])
        offsets[:, 2] -= (base + offsets)[body, 2].min() - sole
        set_coords(basemesh.data, base + offsets)
        fit()
        moved = {n: coords(p.data) - base_proxies[n] for n, p in proxies.items()}
        bones = {b: head - base_bones[b] for b, head in bone_heads(rig).items()}
        if group == "expression":
            # The eyeballs and the joints stay: a face moves on them.
            moved["Eyes"][:] = 0.0
            moved.update(jaw_moves(basemesh, base, offsets, base_proxies, tooth_islands))
            bones = {b: numpy.zeros(3) for b in bones}
        eyes = eye_spheres(base_proxies["Eyes"] + moved["Eyes"])
        for bone, (centre, _) in eyes.items():
            bones[bone] = centre - rest_eyes[bone][0]
        shapes[name] = {"group": group, "body": offsets, "proxies": moved, "bones": bones}
    set_coords(basemesh.data, base)
    fit()
    return shapes, body


def eye_spheres(eyes):
    """The eyeballs (the Eyes' vertices, both of them) as spheres fitted to
    them: eye bone -> (centre, radius)."""
    spheres = {}
    for bone, sign in zip(EYE_BONES, (1.0, -1.0)):
        points = eyes[eyes[:, 0] * sign > 0.0]
        system = numpy.c_[2.0 * points, numpy.ones(len(points))]
        solution = numpy.linalg.lstsq(system, (points ** 2).sum(axis=1), rcond=None)[0]
        centre = solution[:3]
        spheres[bone] = (centre, math.sqrt(solution[3] + centre @ centre))
    return spheres


def islands(mesh):
    """Which connected part of [mesh] each vertex is in, as an index."""
    edges = numpy.empty(len(mesh.edges) * 2, dtype=numpy.int64)
    mesh.edges.foreach_get("vertices", edges)
    first, second = edges.reshape(-1, 2).T
    return connected(numpy.arange(len(mesh.vertices)), first, second)


def connected(labels, first, second):
    """[labels], a number for each thing, made the same for all that the pairs
    [first] and [second] connect, and then counted from 0."""
    while True:
        lowest = numpy.minimum(labels[first], labels[second])
        spread = labels.copy()
        numpy.minimum.at(spread, first, lowest)
        numpy.minimum.at(spread, second, lowest)
        if (spread == labels).all():
            return numpy.unique(labels, return_inverse=True)[1]
        labels = spread


def jaw_moves(basemesh, base, offsets, proxies, parts):
    """How far an expression, which moves the full mesh by [offsets], moves the
    teeth and the tongue ([proxies], at rest): the upper teeth not at all; the
    lower ones and the tongue turn with the jaw, as MPFB's lower-teeth helper
    does. MPFB's own fit stretches them: it scales the teeth by the distance
    between the two rows, which grows as the mouth opens. [parts] are the
    teeth's islands()."""
    lower = base[in_group(basemesh, "helper-lower-teeth")]
    moved = lower + offsets[in_group(basemesh, "helper-lower-teeth")]
    # The turn and the shift that take the helper there best (Kabsch).
    middle, after = lower.mean(axis=0), moved.mean(axis=0)
    left, _, right = numpy.linalg.svd((lower - middle).T @ (moved - after))
    flip = numpy.diag([1.0, 1.0, numpy.sign(numpy.linalg.det(left @ right))])
    turn = left @ flip @ right
    moves = {}
    for name in MOUTH_PROXIES:
        points = proxies[name]
        moves[name] = (points - middle) @ turn + after - points
    # The gums are one part, the largest; each tooth is its own. The lower half
    # of the teeth, by the height of their middles, are the lower row, and the
    # gums go with the nearest tooth.
    teeth = proxies["Teeth"]
    gums = parts == numpy.argmax(numpy.bincount(parts))
    tooth_ids = numpy.unique(parts[~gums])
    heights = numpy.array([teeth[parts == tooth][:, 2].mean() for tooth in tooth_ids])
    lower_row = numpy.isin(parts, tooth_ids[numpy.argsort(heights)[:len(tooth_ids) // 2]])
    to_upper, to_lower = (((teeth[gums][:, None, :] - teeth[row][None, :, :]) ** 2).sum(axis=2).min(axis=1)
                          for row in (~gums & ~lower_row, lower_row))
    still = ~lower_row
    still[numpy.flatnonzero(gums)[to_lower < to_upper]] = False
    moves["Teeth"][still] = 0.0
    return moves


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
        if shape["group"] == "body":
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


def add_shape_keys(parts, shapes, plain):
    """Adds every slider shape to every part as a shape key. The body takes
    the full mesh's offsets through "source_index", made [plain] as the body
    is (make_plain()), the mouth its proxies' (make_mouth()). The Eyes take
    no expression."""
    for part_name, obj in parts.items():
        mesh = obj.data
        if part_name == "Body":
            source = numpy.empty(len(mesh.vertices), dtype=numpy.int64)
            mesh.attributes["source_index"].data.foreach_get("value", source)
        base = coords(mesh)
        obj.shape_key_add(name="Basis", from_mix=False)
        for name, shape in shapes.items():
            if shape["group"] == "expression" and part_name == "Eyes":
                continue
            if part_name == "Body":
                offsets = plain(shape["body"][source])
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
        if shape["group"] == "expression":
            continue
        moved = shape["body"][cranium] - shape["bones"]["head"]
        solution = numpy.linalg.lstsq(system, moved.ravel(), rcond=None)[0]
        residual = float(numpy.linalg.norm((moved.ravel() - system @ solution).reshape(-1, 3), axis=1).max())
        if abs(solution[0]) >= HEAD_FIT_EPSILON or numpy.linalg.norm(solution[1:]) >= HEAD_FIT_EPSILON:
            fits[name] = {"scale": float(solution[0]), "offset": solution[1:]}
            worst = max(worst, (residual, name))
    print(f"build_base_body: {int(cranium.sum())} cranium vertices for the head fit; the worst residual is "
          f"{worst[0] * 1000:.1f} mm ({worst[1]})")
    return fits


def fit_lids(basemesh, body, shapes):
    """How much further each shape opens the eyes: the share it adds to the way
    the upper lid goes to close them (negative: less far). The blink shapes fit
    the base body's eyes; the game multiplies them by 1 plus the blend of these,
    so they close bigger and smaller eyes too, and eyes another expression has
    already narrowed. Prints how far (millimetres) the lids of an eye that two
    shapes open or close further then miss each other at most."""
    base = coords(basemesh.data)
    edges, stops, ways = [], [], []
    for side in "lr":
        move = shapes[f"{EXPRESSION_PREFIX}blink_{side}"]["body"]
        way = numpy.linalg.norm(move, axis=1) * body
        edge = numpy.nonzero(way >= LID_EDGE * way.max())[0]
        still = numpy.nonzero(body & (way < LID_STILL))[0]
        closed = base[edge] + move[edge]
        stops.append(still[[numpy.argmin(((base[still] - point) ** 2).sum(axis=1)) for point in closed]])
        edges.append(edge)
        ways.append(way[edge])
    edge, stop, way = (numpy.concatenate(part) for part in (edges, stops, ways))
    fits = {}
    misses = []
    for name, shape in shapes.items():
        if name.startswith(f"{EXPRESSION_PREFIX}blink_"):
            continue
        opened = (shape["body"][edge] - shape["body"][stop])[:, 2]
        share = float(opened.sum() / way.sum())
        if abs(share) >= LID_EPSILON:
            fits[name] = share
        misses.append(float(numpy.abs(opened - share * way).max()))
    print(f"build_base_body: {len(edge)} vertices on the lids' edges; {len(fits)} shapes change the opening; "
          f"a blink that follows them misses by at most {sum(sorted(misses)[-2:]) * 1000:.1f} mm for two")
    return fits


def write_manifest(path, shapes, head_fits, lid_fits):
    """blend_shapes.json: each shape's group, its bone joint offsets and its
    head fit (fit_head()), in glTF's axes (Y up, +Z forward) and metres, and its
    lid fit (fit_lids())."""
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
        if name in lid_fits:
            manifest[name]["lids"] = round(lid_fits[name], 3)
    lines = []
    for name, shape in manifest.items():
        bones = ",\n".join(f'\t\t\t\t"{bone}": {json.dumps(offset)}' for bone, offset in shape["bones"].items())
        head = f',\n\t\t\t"head": {json.dumps(shape["head"])}' if "head" in shape else ""
        head += f',\n\t\t\t"lids": {json.dumps(shape["lids"])}' if "lids" in shape else ""
        lines.append(f'\t\t"{name}": {{\n\t\t\t"group": "{shape["group"]}",\n\t\t\t"bones": {{'
                     + (f"\n{bones}\n\t\t\t}}" if bones else "}") + head + "\n\t\t}")
    with open(path, "w") as out:
        out.write('{\n\t"_comment": "Generated by tools/blender/build_base_body.py; do not edit.",\n'
                  '\t"shapes": {\n' + ",\n".join(lines) + "\n\t}\n}\n")
    with open(path) as written:
        json.load(written)


def nearest_in_part(whole, whole_parts, kept, kept_parts):
    """For each of the points [kept], which are left of [whole] after a
    decimation, the index of the nearest point of [whole] in the same part: what
    it moves with. The parts are islands(). The nearest of all won't do: teeth
    touch, and the rows overlap, so it can be of a tooth in the other row, and
    then the jaw draws the tooth out into a fang (#331)."""
    nearest = numpy.empty(len(kept), dtype=numpy.int64)
    taken = set()
    for part in numpy.unique(kept_parts):
        mine = numpy.flatnonzero(kept_parts == part)
        # The part it was: the one its points lie nearest to, all together.
        best = None
        for candidate in numpy.unique(whole_parts):
            theirs = numpy.flatnonzero(whole_parts == candidate)
            squares = ((kept[mine][:, None, :] - whole[theirs][None, :, :]) ** 2).sum(axis=2)
            distance = numpy.sqrt(squares.min(axis=1)).mean()
            if best is None or distance < best[0]:
                best = (distance, candidate, theirs[squares.argmin(axis=1)])
        _, was, nearest[mine] = best
        if was in taken:
            sys.exit("build_base_body.py: the decimation split a part of the mouth, or two lie in one place")
        taken.add(was)
    return nearest


def bring_forward(points, middle):
    """[points] of the teeth and the tongue, moved forward to behind the lips (see
    MOUTH_FORWARD), with the roots of the lower gum pulled up (MOUTH_ROOTS).
    [middle] is the height where the rows of teeth meet."""
    away = numpy.clip(numpy.abs(points[:, 2] - middle) - MOUTH_STRAIGHT, 0.0, None)
    moved = points.copy()
    # Blender's front is -Y.
    moved[:, 1] -= numpy.clip(MOUTH_FORWARD - MOUTH_LEAN * away, -MOUTH_FORWARD, None)
    roots = middle - MOUTH_ROOTS
    low = moved[:, 2] < roots
    moved[low, 2] = roots + MOUTH_ROOTS_KEEP * (moved[low, 2] - roots)
    return moved


def follow_lips(teeth, moves, wall, wall_moves, middle):
    """How much further than [moves], MPFB's fit, a slider shape has to move the
    teeth (at [teeth]) for them to stay where they are behind the lips, of which
    the inside is at [wall] and moves by [wall_moves]. The fit alone moves them
    5 mm too far down for a low mouth, out through the lower lip (#341)."""
    side, height, deep = MOUTH_FACING

    def mean_move(points, by):
        facing = ((numpy.abs(points[:, 0]) < side) & (numpy.abs(points[:, 2] - middle) < height)
                  & (points[:, 1] < points[:, 1].min() + deep))
        return by[facing].mean(axis=0)

    return (mean_move(wall, wall_moves) - mean_move(teeth, moves)) * (0.0, 1.0, 1.0)


def uv_islands(mesh):
    """Which connected part of [mesh]'s UV map each face is in, as an index."""
    uvs = mesh.uv_layers.active.data
    corners, first, second = {}, [], []
    for polygon in mesh.polygons:
        for loop in polygon.loop_indices:
            corner = (mesh.loops[loop].vertex_index, *(round(v, 5) for v in uvs[loop].uv))
            first.append(polygon.index)
            second.append(corners.setdefault(corner, polygon.index))
    return connected(numpy.arange(len(mesh.polygons)), numpy.array(first), numpy.array(second))


def make_lining(body, shapes, inside):
    """A dark lining for the mouth, just in front of the inside of the lips and
    cheeks: the points, the faces, the light at each point and each shape's
    offsets. It is a copy of that part of [body], after finish_body(), and moves
    as it does. That part has a piece of the UV map of its own, up to the edge
    of the lips: the piece nearest to [inside], a point in the mouth."""
    points = coords(body)
    pieces = uv_islands(body)
    middles = numpy.array([points[list(polygon.vertices)].mean(axis=0) for polygon in body.polygons])
    piece = pieces[numpy.argmin(((middles - inside) ** 2).sum(axis=1))]
    mine = [polygon for polygon in body.polygons if pieces[polygon.index] == piece]
    seen = {}
    for polygon in mine:
        for edge in polygon.edge_keys:
            seen[edge] = seen.get(edge, 0) + 1
    rim = points[sorted({v for edge, times in seen.items() if times == 1 for v in edge})]
    front = rim[:, 1].min()
    faces = [list(polygon.vertices) for polygon in mine
             if points[list(polygon.vertices), 1].max() < front + LINING_DEPTH]
    used, faces_at = numpy.unique(numpy.concatenate(faces), return_inverse=True)
    ends = numpy.cumsum([0] + [len(face) for face in faces])
    from_rim = numpy.sqrt(((points[used][:, None, :] - rim[None, :, :]) ** 2).sum(axis=2).min(axis=1))
    share = numpy.clip(from_rim / LINING_FADE, 0.0, 1.0)
    normals = numpy.array([body.vertices[v].normal for v in used])
    source = numpy.empty(len(body.vertices), dtype=numpy.int64)
    body.attributes["source_index"].data.foreach_get("value", source)
    return {"points": points[used] + normals * LINING_LIFT * (2.0 * share[:, None] - 1.0).clip(-0.5, 1.0),
            "faces": [faces_at[a:b].tolist() for a, b in zip(ends[:-1], ends[1:])],
            "light": 1.0 - (1.0 - LINING_DARKEST) * share,
            "moves": {name: shape["body"][source[used]] for name, shape in shapes.items()}}


def make_mouth(rig, proxies, shapes, body):
    """The teeth, the gums and the tongue as one part, "Mouth": the teeth with
    TEETH_KEEP of their triangles, each face at its colour's square in
    mouth_albedo.png, rigid on the head bone. A vertex that is left moves as
    the nearest one of its own tooth (nearest_in_part()). With them the lining of
    the mouth of [body] (make_lining()). Takes the two proxies out of [proxies]
    and puts the part's shape offsets in [shapes] ("Mouth")."""
    colours = list(MOUTH_COLOURS)
    teeth_texture = load_rgba(asset_path("teeth/teeth_base/teeth.png"), 512)[..., :3]
    vertices, faces, face_colours, moves = [], [], [], {name: [] for name in shapes}
    for proxy in MOUTH_PROXIES:
        obj = proxies.pop(proxy)
        whole = coords(obj.data)
        copy = obj.copy()
        copy.data = obj.data.copy()
        copy.modifiers.clear()
        bpy.context.collection.objects.link(copy)
        if proxy == "Teeth":
            decimate = copy.modifiers.new("keep", "DECIMATE")
            decimate.ratio = TEETH_KEEP
        mesh = bpy.data.meshes.new_from_object(copy.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        kept = coords(mesh)
        kept_parts = islands(mesh)
        nearest = nearest_in_part(whole, islands(obj.data), kept, kept_parts)
        first = sum(len(part) for part in vertices)
        if proxy == "Teeth":
            # All but the gums, which are the largest part.
            teeth = numpy.flatnonzero(kept_parts != numpy.argmax(numpy.bincount(kept_parts)))
        vertices.append(kept)
        for name, shape in shapes.items():
            moves[name].append(shape["proxies"].pop(proxy)[nearest])
        uvs = mesh.uv_layers.active.data
        for polygon in mesh.polygons:
            faces.append([first + v for v in polygon.vertices])
            if proxy == "Tongue":
                face_colours.append(colours.index("tongue"))
                continue
            u, v = numpy.mean([uvs[loop].uv for loop in polygon.loop_indices], axis=0)
            size = len(teeth_texture)
            texel = teeth_texture[min(int((1.0 - v) * size), size - 1), min(int(u * size), size - 1)]
            saturation = (texel.max() - texel.min()) / max(texel.max(), 1e-4)
            face_colours.append(colours.index("gums" if saturation > GUM_SATURATION else "teeth"))
        for old in (copy, obj):
            bpy.data.objects.remove(old)
    base = numpy.concatenate(vertices)
    base[:, 2] -= MOUTH_SET_DOWN
    middle = base[teeth].mean(axis=0)[2]
    base = bring_forward(base, middle)
    depth = numpy.clip((base[:, 1] - base[:, 1].min()) / MOUTH_DEPTH, 0.0, 1.0)
    light = 1.0 - (1.0 - MOUTH_DARKEST) * smoothstep(depth)
    lining = make_lining(body, shapes, vertices[MOUTH_PROXIES.index("Tongue")].mean(axis=0))
    faces += [[len(base) + v for v in face] for face in lining["faces"]]
    face_colours += [colours.index("gums")] * len(lining["faces"])
    for name, shape in shapes.items():
        if shape["group"] != "expression":
            further = follow_lips(base[teeth], numpy.concatenate(moves[name])[teeth], lining["points"],
                                  lining["moves"][name], middle)
            moves[name] = [move + further for move in moves[name]]
        moves[name].append(lining["moves"][name])
    base = numpy.concatenate((base, lining["points"]))
    light = numpy.concatenate((light, lining["light"]))
    mesh = bpy.data.meshes.new("Mouth")
    mesh.from_pydata([tuple(point) for point in base], [], faces)
    layer = mesh.uv_layers.new(name="UVMap")
    for polygon, colour in zip(mesh.polygons, face_colours):
        polygon.use_smooth = True
        for loop in polygon.loop_indices:
            layer.data[loop].uv = ((colour + 0.5) / len(colours), 0.5)
    attribute = mesh.color_attributes.new("Color", "BYTE_COLOR", "POINT")
    for i, value in enumerate(light):
        attribute.data[i].color = (value, value, value, 1.0)
    mesh.color_attributes.active_color = attribute
    mouth = bpy.data.objects.new("Mouth", mesh)
    bpy.context.collection.objects.link(mouth)
    mouth.vertex_groups.new(name="head").add(list(range(len(base))), 1.0, "REPLACE")
    mouth.parent = rig
    mouth.modifiers.new("Armature", "ARMATURE").object = rig
    for name, shape in shapes.items():
        shape["proxies"]["Mouth"] = numpy.concatenate(moves[name])
    return mouth


def plain_vertices(points):
    """Which of [points], on the neutral body, are to be plain (PLAIN)."""
    return numpy.any([numpy.linalg.norm(points - numpy.array(centre), axis=1) < radius
                      for centre, radius in PLAIN], axis=0)


def make_plain(body):
    """What takes the modelled detail off the finished [body] where it is to be plain: a function
    that turns its vertices, or how far a shape moves them, into those of the surface that bends
    least between the vertices round it. It is one linear step for them all, so every mix of
    sliders is as smooth."""
    mesh = body.data
    points = coords(mesh)
    inside = plain_vertices(points)
    mesh.calc_loop_triangles()
    triangles = numpy.empty(len(mesh.loop_triangles) * 3, dtype=numpy.int64)
    mesh.loop_triangles.foreach_get("vertices", triangles)
    triangles = triangles.reshape(-1, 3)
    # The surface's Laplacian, from the triangles within two rings of what moves.
    near = inside
    for _ in range(2):
        grown = near.copy()
        grown[triangles[near[triangles].any(axis=1)]] = True
        near = grown
    counted = near[triangles].all(axis=1)
    # Round what moves, some vertices have triangles that do not count: their Laplacian does not either.
    whole = near.copy()
    whole[triangles[~counted]] = False
    triangles = triangles[counted]
    used = numpy.flatnonzero(near)
    place = numpy.full(len(points), -1)
    place[used] = numpy.arange(len(used))
    laplacian = numpy.zeros((len(used), len(used)))
    areas = numpy.zeros(len(used))
    for corner in range(3):
        a, b, c = (triangles[:, (corner + i) % 3] for i in range(3))
        to_b, to_c = points[b] - points[a], points[c] - points[a]
        twice = numpy.linalg.norm(numpy.cross(to_b, to_c), axis=1)
        weight = 0.5 * (to_b * to_c).sum(axis=1) / twice
        for i, j in ((b, c), (c, b)):
            numpy.add.at(laplacian, (place[i], place[j]), weight)
            numpy.add.at(laplacian, (place[i], place[i]), -weight)
        numpy.add.at(areas, place[a], twice / 6.0)
    rows = whole[used]
    bend = laplacian[rows] / numpy.sqrt(areas[rows])[:, None]
    moves = inside[used]
    solve = -numpy.linalg.lstsq(bend[:, moves], bend[:, ~moves], rcond=None)[0]

    def plain(values):
        out = values.copy()
        out[used[moves]] = solve @ values[used[~moves]]
        return out

    return plain


def under_jaw(base, head, ears):
    """Which vertices lie under the jaw line. [head] and [ears] mark the head
    bone's vertices and the ears'."""
    ear_front, ear_bottom = base[ears, 1].min(), base[ears, 2].min()
    lower_face = base[head & (base[:, 2] < ear_bottom)]
    chin = lower_face[lower_face[:, 1] < lower_face[:, 1].min() + CHIN_DEPTH]
    front, back = chin[:, 1].min(), ear_front
    share = numpy.clip((base[:, 1] - front) / (back - front), 0.0, 1.0)
    low, high = chin[:, 2].min() + JAW_ABOVE_CHIN, ear_bottom - JAW_BELOW_EARS
    return base[:, 2] < low + (high - low) * share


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
    zones[head & under_jaw(base, head, ears)] = names.index("neck")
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


def stylise(rgba):
    """The eyes, simplified: Kuwahara strokes twice, then soft colour bands."""
    out = rgba.copy()
    out[..., :3] = soft_bands(kuwahara(kuwahara(rgba[..., :3], KUWAHARA_RADIUS), KUWAHARA_RADIUS // 2), SATURATION)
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
    eyes = load_rgba(asset_path(EYE_TEXTURE), 512)
    eyes[..., 3] = 1.0
    mask = iris_mask(eyes[..., :3])
    write_png(os.path.join(out_dir, "eyes_albedo.png"), grey_irises(stylise(eyes), mask))
    mask_rgba = numpy.ones_like(eyes)
    mask_rgba[..., :3] = mask[..., None]
    write_png(os.path.join(out_dir, "eyes_iris_mask.png"), mask_rgba)

    mouth = numpy.ones((MOUTH_SWATCH, MOUTH_SWATCH * len(MOUTH_COLOURS), 4), dtype=numpy.float32)
    for i, colour in enumerate(MOUTH_COLOURS.values()):
        mouth[:, i * MOUTH_SWATCH:(i + 1) * MOUTH_SWATCH, :3] = colour
    write_png(os.path.join(out_dir, "mouth_albedo.png"), mouth)

    # Brows and lashes keep their alpha (the shader cuts them out) and take a
    # single dark colour from the shader; only the alpha matters here.
    for name, relative in (("eyebrows", EYEBROWS), ("eyelashes", EYELASHES)):
        source = load_rgba(asset_path(relative.replace(".mhclo", ".png")), 512)
        out = numpy.ones_like(source)
        out[..., 3] = source[..., 3]
        write_png(os.path.join(out_dir, f"{name}_albedo.png"), out)


# --- Export ------------------------------------------------------------------


def export_glb(path, rig, parts, eyes):
    """Writes the .glb. [eyes] are the eyeballs (eye_spheres()), for their
    bones."""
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
    add_eye_bones(path, eyes)


def add_eye_bones(path, eyes):
    """Gives the GLB at [path] a bone in the middle of each eyeball ([eyes],
    eye_spheres()), a child of the head bone that lies as it does, and the
    Eyes mesh a skin of these two alone. They are added to the file rather
    than to the rig, because Blender writes one skin for the whole rig: the
    other meshes' would then name 55 bones, and no gear or hair made for the
    53 would fit it (CharacterGear._same_binds())."""
    gltf, binary = glb_quantize.read_glb(path)
    binary = bytearray(binary)
    nodes = gltf["nodes"]
    parents = {child: index for index, node in enumerate(nodes) for child in node.get("children", [])}
    head = next(index for index, node in enumerate(nodes) if node.get("name") == "head")
    to_head = numpy.identity(4)
    index = head
    while index is not None:
        to_head = node_matrix(nodes[index]) @ to_head
        index = parents.get(index)

    def add_view(raw, target=None):
        binary.extend(b"\0" * (-len(binary) % 4))
        view = {"buffer": 0, "byteOffset": len(binary), "byteLength": len(raw)}
        if target is not None:
            view["target"] = target
        binary.extend(raw)
        gltf["bufferViews"].append(view)
        return len(gltf["bufferViews"]) - 1

    def add_accessor(values, kind, component_type, target=None):
        view = add_view(values.tobytes(), target)
        gltf["accessors"].append({"bufferView": view, "componentType": component_type, "count": len(values),
                                  "type": kind})
        return len(gltf["accessors"]) - 1

    joints, binds = [], []
    for name, (centre, _) in eyes.items():
        x, y, z = centre
        at = numpy.array([x, z, -y, 1.0])
        joints.append(len(nodes))
        nodes.append({"name": name, "translation": [float(v) for v in (numpy.linalg.inv(to_head) @ at)[:3]]})
        bone = to_head.copy()
        bone[:, 3] = at
        binds.append(numpy.linalg.inv(bone).T)  # glTF's matrices are stored by column.
    nodes[head].setdefault("children", []).extend(joints)
    gltf["skins"].append({"name": "Eyes", "joints": joints,
                          "inverseBindMatrices": add_accessor(numpy.array(binds, dtype="<f4").reshape(-1, 16),
                                                              "MAT4", glb_quantize.FLOAT)})
    holder = next(node for node in nodes if node.get("name") == "Eyes" and "mesh" in node)
    holder["skin"] = len(gltf["skins"]) - 1
    for primitive in gltf["meshes"][holder["mesh"]]["primitives"]:
        attributes = primitive["attributes"]
        points = glb_quantize.accessor_values(gltf, bytes(binary), attributes["POSITION"])
        bones = numpy.zeros((len(points), 4), dtype=numpy.uint8)
        # The character's left is +X, as in Blender.
        bones[:, 0] = points[:, 0] < 0.0
        weights = numpy.zeros((len(points), 4), dtype="<f4")
        weights[:, 0] = 1.0
        attributes["JOINTS_0"] = add_accessor(bones, "VEC4", glb_quantize.UNSIGNED_BYTE, glb_quantize.ARRAY_BUFFER)
        attributes["WEIGHTS_0"] = add_accessor(weights, "VEC4", glb_quantize.FLOAT, glb_quantize.ARRAY_BUFFER)
    gltf["buffers"][0]["byteLength"] = len(binary)
    glb_quantize.write_glb(path, gltf, bytes(binary))


def node_matrix(node):
    """A glTF node's own transform, as a 4x4 matrix."""
    if "matrix" in node:
        return numpy.array(node["matrix"], dtype=numpy.float64).reshape(4, 4).T
    x, y, z, w = node.get("rotation", (0.0, 0.0, 0.0, 1.0))
    turn = Quaternion((w, x, y, z)).to_matrix()
    matrix = numpy.identity(4)
    matrix[:3, :3] = numpy.array(turn) * numpy.array(node.get("scale", (1.0, 1.0, 1.0)))
    matrix[:3, 3] = node.get("translation", (0.0, 0.0, 0.0))
    return matrix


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
FILES = ("base_body.glb", "blend_shapes.json", "zones.json", "eyes_albedo.png",
         "eyes_iris_mask.png", "mouth_albedo.png", "eyebrows_albedo.png", "eyelashes_albedo.png")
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
    lid_fits = fit_lids(basemesh, body, shapes)

    finish_body(basemesh)
    plain = make_plain(basemesh)
    set_coords(basemesh.data, plain(coords(basemesh.data)))
    proxies["Mouth"] = make_mouth(rig, proxies, shapes, basemesh.data)
    parts = dict(proxies, Body=basemesh)
    rig.name = rig.data.name = "Armature"
    bake_vertex_ao(parts["Body"], body_zones(parts["Body"], rig, coords(proxies["Eyebrows"].data)))
    assign_materials(parts)
    add_shape_keys(parts, shapes, plain)

    # Exported facing +Z (glTF's front), with the feet at y = 0.
    export_glb(os.path.join(out_dir, "base_body.glb"), rig, parts, eye_spheres(coords(proxies["Eyes"].data)))
    write_manifest(os.path.join(out_dir, "blend_shapes.json"), shapes, head_fits, lid_fits)
    write_zones(os.path.join(out_dir, "zones.json"))
    write_textures(out_dir)
    if manifest is not None:
        manifest.record(owned[ASSET_ID], asset_manifest.tool_path(__file__))

    top = max((rig.matrix_world @ v.co).z for v in parts["Body"].data.vertices)
    print(f"build_base_body: {len(parts['Body'].data.vertices)} body vertices, "
          f"{len(rig.data.bones)} bones, {len(shapes)} blend shapes, {top:.3f} m tall; wrote {out_dir}")


if __name__ == "__main__":
    main()

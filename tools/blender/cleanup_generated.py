"""Turns the raw models of the AI asset pipeline into game assets
(docs/ASSET_PIPELINE.md, "The cleanup").

    tools/blender/run.sh tools/blender/cleanup_generated.py --batch asset_batches/hair_01.json [--in DIR] [--images DIR] [--out DIR] [--report FILE] [--only ID]... [--all] [--force] [--dry-run]

For every raw model images_to_3d.py made (<in>, by default
<data>/<batch>/models/<id>_<n>.glb, Draco-compressed or not, where <data> is
$RPG_ASSET_DATA, else asset_runs/ in the repo), it runs one Blender process
(a worker) that:

1. joins the model's meshes, welds them, and turns the model to face -Y
   (Blender's front, glTF's +Z). Pixal3D's model faces the camera that
   took the image, at +Y, turned by the framing's view_yaw_deg; when the
   model has clear walls, the wall that faces the camera most squarely
   becomes its front instead (see WALL_CLARITY); when it has none but is
   mirror-symmetric (an anvil, a lantern), its mirror plane is lined up
   with the front the same way (see MIRROR_CLARITY). A mannequin bust
   ("bust" in kinds.json: hair and beards) is turned by the mannequin
   instead: near the view's turn or the turn the other way, whichever fits
   the mannequin bust tools/blender/mannequin_bust.json best, by its mirror
   plane there when that is clear (see BUST_REFERENCE). A model of a kind that
   stands on its base (origin "base") is first turned upright: onto the
   flat face it rests on, else by the framing's view_pitch_deg; a ghost
   garment ("ghost" in kinds.json: gear, worn by an invisible body that
   holds it upright) is never stood on its hem, and a mannequin bust
   ("bust": hair and beards) never on the slanted cut across its chest:
   each is only turned back by view_pitch_deg. When the image's cast
   shadow became flat plates at the model's base, apart from it, or a thin
   skirt of the shadow's grey fused to its foot, they are deleted and the
   model is turned again without them (see SHADOW_LAYER and SKIRT_THICK);
2. scales it so the longest side of its bounding box is the asset's size_m
   (its kind's, in tools/asset_pipeline/kinds.json, unless the batch entry
   gives one), at 1 unit = 1 m, and puts its origin at the base or the
   centre of that box, as the kind says. A model of a boxy kind (furniture,
   a container: "square_up" in kinds.json) with clear walls is then squared
   up: its walls are made upright and opposite walls parallel, and its top
   level (see SQUARE_SAMPLES). A model of a round kind (a vessel:
   "round_up") whose horizontal slices are oval the same way is rounded up:
   each slice stretched along their short axis until it is round (see
   ROUND_SAMPLES);
3. remeshes it (voxels, REMESH_VOXELS across its longest side) into a clean,
   closed shell and drops the floating fragments (pieces under FRAGMENT of
   the main piece's area). Every remesh grows the model a little first and
   shrinks the shell back after, so sheets thinner than a voxel (a crate's
   floor) don't break up into holes (see THICKEN). When the fragments of a
   plain remesh are FOLIAGE of the area or more, and still FOLIAGE_FINE or
   more in a plain remesh twice as fine (where thin sheets, a ghost
   garment's cloth, hold together), the model is mostly leaves, needles or
   twigs (trees, bushes): it is reported as needing a foliage approach and
   skipped;
4. simplifies the shell to the fewest triangles that stay within the kind's
   tolerance of it (LOD0); the kind's triangles (or the batch entry's) is a
   ceiling, and LOD0 is at the ceiling when even that is not within the
   tolerance. When the shell can't be simplified to its ceiling (its tiny
   tunnels stop the collapse), coarser shells are tried (SHELL_VOXELS); when
   none can, the model is reported as needing a foliage approach;
5. unwraps LOD0 and bakes onto it, at the kind's texture size: the raw
   model's base colour (the albedo), a normal map of its broad forms (from
   the shell simplified to BROAD_TRIANGLES), and a condition mask for
   per-instance wear: R the cavities (ambient occlusion of the shell), G the
   convex edges (the pointiness of a coarser remesh), B the metal (the raw
   model's metallic). Each bake fills the whole texture, so a LOD's face
   that spans the gaps between LOD0's UV islands never shows them black
   (see Baker). The material is matte (roughness 1, metallic 0), for
   the painterly prop shader (scenes/world/painterly_prop.gdshader);
6. simplifies LOD0 further to the kind's lod_ratios of its triangles,
   sharing its texture, each within a looser tolerance (see LOD_SLACK).
   When the tiny tunnels of LOD0 stop that short, a LOD comes from a
   coarser shell instead, with LOD0's UVs carried over onto it, so it
   still shares LOD0's texture and condition mask (LOD_SHELL_VOXELS);
7. writes <out>/<id>_<n>.glb (by default assets/generated/<batch>/), with
   the meshes <id>_<n>_LOD0, _LOD1, …, and beside it its three textures,
   each once, as PNG files: the albedo <id>_<n>_albedo.png and the normal
   map <id>_<n>_normal.png, which the .glb's material references by URI
   (not embedded: Godot imports them as ordinary textures and extracts
   nothing, #147), and the condition mask <id>_<n>_condition.png, which it
   doesn't: glTF has no slot for a mask like it (its occlusion and
   metallic-roughness textures would read the channels as other things).

It also keeps each model's report beside the assets, in
<out>/cleanup_report.json (the same as --report's, merged with the report of
earlier runs there, so an --only run updates just its models), for the
triage app (scenes/debug/asset_triage.tscn, #135): committed, as build data.

A worker that fails, uses more than --max-memory GB or runs longer than
--timeout minutes is stopped and reported, and the run goes on with the
next model; the run then exits 1.

Asset IDs are the raw files' names (<id>_<n>). It builds the ones named with
--only, all with --all, else those missing or draft in
tools/asset_manifest.json, refuses to overwrite an approved one without
--force, and lists what it writes as draft (docs/DESIGN.md, "Asset
lifecycle"): all four files of each model, with the provenance to make it
again: the batch, the asset's id, the variant and the sha256 of the source
image (<images>/<id>_<n>.png; by default the directory above <in>). With --out elsewhere than the default,
the manifest is not read or written, unless --manifest names one.

--dry-run validates the batch, finds the raw models and prints the plan; it
also runs outside Blender (python3 tools/blender/cleanup_generated.py
--batch … --dry-run), with no GPU. So does a real run, which then starts
the workers with --blender (default: $BLENDER, else `blender`).
"""

import argparse
import hashlib
import json
import math
import os
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import time
import traceback
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "asset_pipeline"))
import asset_manifest  # noqa: E402
import batch as batches  # noqa: E402

PROG = "cleanup_generated.py"
GENERATED = os.path.join(batches.REPO, "assets", "generated")
# The files of a model's asset, by role: <id>_<n> and the suffix. The .glb
# references the albedo and the normal map by their file names.
SUFFIXES = {"glb": ".glb", "albedo": "_albedo.png", "normal": "_normal.png", "condition": "_condition.png"}

# Orientation. Pixal3D's model faces the camera that took the image, which
# is at +Y (glTF's -Z), level, looking at the model: so it faces +Y, turned
# by the framing's view_yaw_deg and tilted towards the camera by the view's
# pitch. FACING_DEG turns +Y to -Y.
FACING_DEG = 180.0
# A model that stands on its base (its kind's origin is "base") is turned
# upright onto the largest flat face of its convex hull that faces down
# within MAX_TILT_DEG of the camera's down, if that face has at least
# SUPPORT_SHARE of the hull's area; faces within SUPPORT_ANGLE_DEG of one
# another are one face. Otherwise the framing's view_pitch_deg is undone.
# A ghost garment (a kind with "ghost": gear) is made worn by an invisible
# body that holds it upright, and its hem is no base: where it isn't level
# (a vest's V-front points hang lower than its back), the flat face under
# it would tilt it (the test set's vest 23 degrees, #145). So only the
# view's pitch is undone: on the test set the garments' bodies then stand
# within 4 degrees of upright.
# A mannequin bust (a kind with "bust": hair, beard) has no base either:
# its bottom is where the image cut it off, across the chest, often
# slanted. Stood on that cut, 9 of queue_01's 34 busts leaned 14 to 37
# degrees (#163); the 25 the owner kept had no flat face under them but
# for 6 (2 to 20 degrees), so were turned as Pixal3D made them. So, as for
# a ghost garment, only the view's pitch is undone.
MAX_TILT_DEG = 40.0
SUPPORT_SHARE = 0.04
SUPPORT_ANGLE_DEG = 3.0
HULL_POINTS = 20000
# A model with clear walls (a chest, a shelf, a blade; not a barrel) is
# instead turned so that the wall that faces the camera most squarely faces
# the front: the turn within 45 degrees of FACING_DEG that lines its walls
# up with the axes. That holds when the image turned the subject the other
# way than the framing asked, as it did the test set's chair, bookshelf and
# workbench. The walls are clear when the near-vertical faces' normals have
# a four-fold pattern of at least WALL_CLARITY (the size of their fourth
# angular harmonic, weighted by area: 1 for a box; a bow's recurved limbs
# make 0.28, a key 0.33).
WALL_CLARITY = 0.3
ORIENT_SAMPLES = 40000
# A model without clear walls (a bust, an anvil, a lantern; not a plain
# round bottle) is turned by its bilateral symmetry instead, when it has
# one: the vertical mirror plane through its surface's centroid that maps
# its surface onto itself best is turned, within 45 degrees of FACING_DEG,
# to line up with the axes, as the walls are. That holds when the image
# turned the subject the other way than the framing asked, as it did the
# test set's beard bust. Mirrored, MIRROR_QUERIES of MIRROR_SAMPLES points
# on the surface are on average a distance (a share of the model's size)
# from the nearest of them; the plane is searched every MIRROR_STEP_DEG
# degrees, then MIRROR_FINE_DEG round the best. The symmetry is clear when
# that plane's distance is at most MIRROR_FIT and at most 1 - MIRROR_CLARITY
# of the median plane's (1 - best / median is 0.16 for a round potion
# bottle; 0.83 for the beard bust, 0.71 for the anvil, and 0.55 for a
# barrel, whose staves mirror much alike).
MIRROR_SAMPLES = 20000
MIRROR_QUERIES = 2000
MIRROR_STEP_DEG = 2.0
MIRROR_FINE_DEG = 0.25
MIRROR_FIT = 0.015
MIRROR_CLARITY = 0.5
# A mannequin bust (a kind with "bust": hair, beard) is turned by the
# mannequin it is made on instead (#96): the bust is much the same in every
# image of the hair framing, but the hair on it needn't be symmetric. Of
# queue_01's 34 busts, 9 had no clear mirror plane (a braid over one
# shoulder: hair_long_braid_1 1.55% off, beard_full_round_2 2.07%), and the
# view's turn left those whose image turned the bust the other way 70
# degrees off the front; and the best plane can be the one across the bust,
# not the one down its middle (hair_low_ponytail_3's, 0.7% off), which
# turned it 90 degrees off. So the front is looked for near the view's turn
# and near the turn the other way (the image's three-quarter view to the
# viewer's right instead of left), within BUST_WINDOW_DEG of each (queue_01's
# fronts were at most 13 degrees from the nearer). There, the mirror
# plane is searched for as above (every MIRROR_STEP_DEG, then
# MIRROR_FINE_DEG), but measured over the BUST_MIRROR_KEEP of the mirrored
# points nearest the surface (a braid's mirror image falls in the air, and
# is left out), and lined up with the front when it is clear (at most
# MIRROR_FIT off, and not at the window's edge); else the turn within the
# window (every BUST_GRID_DEG) that fits the mannequin best is taken. Of the
# two, the turn that fits the mannequin best wins. BUST_REFERENCE is the
# mannequin: points on a raw bust with a short, symmetric style, facing the
# front and made symmetric, without the bottom of the bust, where images
# cut it off differently (made by make_mannequin_bust.py). Turned so, it is
# scaled and moved to fit MIRROR_SAMPLES points on the model's surface (its
# pitch undone) best, each time matching each of its points to the nearest
# on the model and fitting the BUST_KEEP of them that are nearest (the rest
# are a braid's or a beard's), up to BUST_ITERATIONS times, until it moves
# less than BUST_SETTLE of its size; its fit is how far those are then, on
# average, as a share of its size. On queue_01 the mirror plane was clear
# near one of the two turns for all 34 (0.4 to 1.2% off), and that turn fit
# the mannequin best for all 34 (the other turn's fit was 1.2 to 7.8 times
# as far off), so each faces the front. Without the mirror planes, the
# mannequin alone chose the same side for all 34, within 8 degrees of
# their planes (its shape varies a little from image to image).
BUST_REFERENCE = os.path.join(HERE, "mannequin_bust.json")
BUST_WINDOW_DEG = 20.0
BUST_MIRROR_KEEP = 0.7
BUST_KEEP = 0.95
BUST_ITERATIONS = 30
BUST_SETTLE = 1e-5
BUST_GRID_DEG = 5.0

# Squaring up (#102). Pixal3D builds a model from one perspective image, and a
# boxy model can come out with walls that lean a little: on the test set two
# of the crate's walls leaned in 2.3 and 2.7 deg, so it narrowed towards the
# top; the chest's walls leaned up to 2.2 deg, the table's top tilted 1.1 deg
# (docs/ASSET_PIPELINE.md, "Squaring up"). A model of a kind with "square_up"
# (furniture, containers; never an organic kind, whose near-flat faces aren't
# meant to be flat) that has clear walls (see WALL_CLARITY; so a barrel is
# left alone) is squared up after it is turned and scaled, before it is
# remeshed, so its tolerance is measured against the squared shape. Its walls
# are the dominant flat regions facing +X, -X, +Y and -Y: of SQUARE_SAMPLES
# points on its surface, those on that side of the model (in the outer
# SQUARE_OUTER of the way from the middle of its bounding box to that side:
# not the inner face of a table's leg, nor the inside of the opposite wall,
# which a raw model can have) whose normal is within SQUARE_NORMAL_DEG of the
# axis; of those, the most at one depth (to SQUARE_FIT of its size), with a
# plane fitted to them. A wall counts when it is solid (its points cover
# SQUARE_FILL of the rectangle they span, in a grid of SQUARE_GRID x
# SQUARE_GRID: not a table's legs, whose splay is meant; the test set's
# covered 0.38 to 0.59, its walls 0.78 or more), spans SQUARE_SPAN of the
# model's height, and leans, and is turned from its axis in plan, at most
# SQUARE_MAX_DEG. Its top is the dominant flat region facing up in its upper
# part (above SQUARE_TOP of its height: not a crate's floor), when it is solid
# too (not an open crate's rim), spans SQUARE_SPAN of the model's width and
# depth and tilts at most SQUARE_MAX_DEG. Every vertex is then moved, not just
# the walls': across, in proportion to its height and its place along the
# other axis, so that each wall is upright and square with the axes (with both
# walls of a pair, the vertices between them are spread between the walls'
# places at their middle, so the pair is parallel); and up or down, in
# proportion to its height, so the top is level. So a lock, a band or a handle
# on a wall moves with it. This is done SQUARE_PASSES times, as each fix
# shifts the others a little, and each pass straightens the walls the one
# before it found (a wall turned more than SQUARE_MAX_DEG at first can come
# within it); every pass measures on the same samples' seed, so its fixes
# settle instead of chasing fresh samples of a wall that isn't quite flat
# (the test set's bookshelf's back bows by a few centimetres). The model is
# left as the pass that brought its walls and top nearest square has it, or
# as it was when none did (#129).
SQUARE_SAMPLES = 200000
SQUARE_NORMAL_DEG = 30.0
SQUARE_FIT = 0.008
SQUARE_SPAN = 0.5
SQUARE_OUTER = 0.5
SQUARE_FILL = 0.7
SQUARE_GRID = 12
SQUARE_MAX_DEG = 5.0
SQUARE_TOP = 0.5
SQUARE_MIN_POINTS = 200
SQUARE_PASSES = 6
SQUARE_SEED = 2

# Rounding up (#126). Pixal3D sometimes builds a round model with a squashed
# footprint: the test set's barrel is 1.19 : 1 from above, squashed along the
# line of sight of the camera that took the image, its rim less (1.07 : 1);
# the other round props are round to within 1-4% (docs/ASSET_PIPELINE.md,
# "Round footprints"). A model of a kind with "round_up" (vessels: barrels,
# bottles, jars, pots, buckets, columns) is rounded up after it is turned and
# scaled, before it is remeshed. Of ROUND_SAMPLES points on its surface, those
# within ROUND_BAND of its height of the middle of each of ROUND_SLICES
# horizontal slices are its slice (at least ROUND_MIN_POINTS of them, or it
# has no outline); the slice's outline is the farthest point
# in each of ROUND_BINS directions from its centre (twice: from the mean of
# its points, then from the centre of that outline), and its ellipse the one
# with the outline's area moments. A slice is round or oval when that
# ellipse fits its outline: no direction is empty, and its outline is
# ROUND_FIT or less off the ellipse (the root mean square of the share each
# direction's radius is off: the test set's barrel is 0.4-1.7% off and the
# potion bottle's body 0.2-2.1%, the slices through the lantern's frame
# 4.7% or more). The model is rounded up when such slices span ROUND_SPAN
# of its height (its main body, not a frame or a handle), their median is
# oval by ROUND_MIN or more (long : short; less is round enough), and the
# long axes of the oval ones (by ROUND_MIN) are turned the same way, within
# ROUND_TURN_DEG of their mean. Each slice is then stretched along the
# common short axis by the factor that makes its outline's area moments the
# same along both axes; a slice that isn't round or oval gets its
# neighbours' (and the ends the nearest's), and the factors are smoothed by
# a running median of ROUND_SMOOTH slices. Each vertex is stretched by the
# factor at its height (between the slices' middles, in proportion), about
# the slices' common centre (the test set's barrel's staves by up to 1.22,
# its rim by 1.07); then the model is scaled back to size.
ROUND_SAMPLES = 400000
ROUND_SLICES = 40
ROUND_BAND = 0.006
ROUND_BINS = 120
ROUND_MIN_POINTS = 300
ROUND_FIT = 0.03
ROUND_SPAN = 0.5
ROUND_MIN = 1.02
ROUND_TURN_DEG = 5.0
ROUND_SMOOTH = 3

# The shell: a voxel remesh this many voxels across the model's longest side.
REMESH_VOXELS = 256
# A sheet thinner than a voxel falls between the voxels' centres in places,
# and the remesh leaves holes there: stripes across it where it runs at a
# slant to the grid. Pixal3D models a crate's floor as two faces 2 mm
# apart, under the 256-voxel shell's 3 mm (#111). So every remesh grows the
# model this many voxels along its normals first, which makes such a sheet
# over a voxel thick, and shrinks the shell back by as much after it.
# Only the foliage test (see FOLIAGE) remeshes the model as it is: grown,
# thin leaves and twigs would hold together instead of breaking off.
THICKEN = 0.6
# Pieces of the shell with less than this share of the main piece's area are
# dropped. When they are FOLIAGE of its whole area or more in a plain
# remesh (the model not grown first, see THICKEN), the model may be mostly
# thin leaves, needles or twigs that break up at this resolution, and need
# a foliage approach. Or it may be thin sheets: Pixal3D builds every surface
# as two faces about 0.55 voxels of the 256-voxel shell apart, and where
# that is all a part is (open cloth, a strap, a lens; a closed model's
# inside is filled) the plain remesh keeps it only where the voxels'
# centres fall inside it, so it breaks up into lace (#141: the test set's
# ghost coat 4.1%, vest 4.4% and breastplate 7.2%, the goggles 10.7%). So
# such a model is remeshed plain again, FOLIAGE_VOXELS across, where those
# sheets are over a voxel thick: thin sheets hold together there (the four:
# 0.09% at most), while leaves and twigs, separate or barely attached,
# still break off (the test set's trees: 2.3% to 3.4%). It needs a foliage
# approach only when they are still FOLIAGE_FINE or more; otherwise its
# shell (grown first, see THICKEN) keeps the sheets whole and it is cleaned
# up.
FRAGMENT = 0.01
FOLIAGE = 0.04
FOLIAGE_VOXELS = 2 * REMESH_VOXELS
FOLIAGE_FINE = 0.01
# Cast shadows. When the image has a shadow cast on the ground, Pixal3D can
# build it as flat plates at the model's base, apart from it (#143: the
# test set's potion bottle had three, 0.7 mm thick, 7% of its area).
# A piece of the shell (not the main one, nor a fragment) is such a plate
# when it lies wholly in the bottom SHADOW_LAYER of the model's height, is
# at least SHADOW_BROAD times as wide as it is high, and carries nothing:
# the pieces that stand up out of that layer from above its top reach,
# within SHADOW_LAYER above its top, into under SHADOW_CARRY of its
# footprint (counted in cells, SHADOW_CELLS across it). A piece that
# stands beside it on the ground, as the model does by its shadow, never
# carries it. A second piece that stands up is kept (a pair of boots, the
# gloves), and so is a base board something stands on.
# The plates are deleted from the raw model, which is then turned and
# scaled again without them (so they can't skew its size or its front),
# and looked at again, up to SHADOW_SEARCHES times in all: moved, the
# model falls differently on the voxels' grid, and a plate that touched it
# can come apart (the potion bottle's third, under its belly).
SHADOW_LAYER = 0.08
SHADOW_BROAD = 4.0
SHADOW_CARRY = 0.1
SHADOW_CELLS = 24
SHADOW_SEARCHES = 3
# A cast shadow can also be fused into the model's own raw part, as a thin
# skirt at its foot (#144: the test set's potion bottle, after its plates
# had gone: dark grey flaps 2 to 3 cm out from its foot, under 6 mm off
# the ground, under its belly). Its shape can't tell it from a real flared
# foot, but the shadow's colour can: the ground's grey in shade, much
# darker than the model and no warmer. Looked at in columns of the shell (a
# voxel square, along z) in the bottom SHADOW_LAYER of the model's height,
# a skirt column is one whose lowest solid
# - belongs to the shell's main piece (a separate piece is a plate, or is
#   kept; see SHADOW_LAYER),
# - is a sheet at most SKIRT_THICK voxels thick, with nothing above it for
#   SKIRT_CLEAR voxels (a foot or a plinth is solid; the model's floor
#   above a hollow foot is not on the ground), and
# - is shadow-coloured: the raw model's albedo on the face nearest to the
#   sheet's top is under SKIRT_DARK of the model's median luminance (by
#   area), under SKIRT_GREY saturated, and its blue at least its red (the
#   test set's shadows are a cool grey; the dark wood, leather and roots
#   at a base are warm).
# Each patch of skirt columns (touching at their sides or corners) is a
# shadow, when it has at least SKIRT_MIN columns. The raw model's faces
# whose every corner lies in its columns or the next ones, from a voxel
# under the sheet to a voxel over it, are deleted (a face that reaches
# further, into a plinth the shadow runs into, stays), and so is each part
# of the rest that they leave loose: one they touch that lies wholly under
# the highest sheet (a voxel over it), as the far edge of a sheet can. The
# model is then turned and looked at again as for the plates. On the test set only the
# bottle has any (its skirt 0.37-0.51 of its median luminance, 0.11-0.2
# saturated); the closest others are the street lamp's made-up bracket (as
# dark and grey, but a separate piece) and the oak's roots (warm brown).
SKIRT_THICK = 2.5
SKIRT_CLEAR = 4.0
SKIRT_DARK = 0.6
SKIRT_GREY = 0.3
SKIRT_MIN = 16
# The report's bounds (each model's "bounds"): the triage app flags a value
# past one. A squared-up model's lean after (in degrees): LOD0's tolerance
# keeps a wall's angle to within about 0.8 deg, and 2 deg shows (see
# SQUARE_SAMPLES); a rounded-up model's oval after (long : short): rounder
# than ROUND_MIN is round enough; the pieces its shell is in (more are
# floating pieces); and the share of the area dropped as fragments (as much as
# FRAGMENT may be a part that broke off).
REPORT_BOUNDS = {"lean_deg": 1.0, "oval": ROUND_MIN, "pieces": 1, "dropped_area": FRAGMENT}
# The report kept beside the assets.
REPORT_NAME = "cleanup_report.json"
# The shells LOD0 is simplified from, finest first: a coarser one closes
# the tiny tunnels and slits that stop a collapse (a collapse can't remove a
# hole, and each costs triangles), but loses thin parts. The next is tried
# only when LOD0 can't get down to its ceiling from this one.
SHELL_VOXELS = (REMESH_VOXELS, 128, 64)
# Vertices closer than this share of the model's size are one vertex.
WELD = 1e-5

# Simplifying. The error is the PERCENTILE-th percentile of the distance
# between LOD0 and the shell, both ways, at ERROR_SAMPLES points of each,
# as a share of the model's size (its longest side).
ERROR_PERCENTILE = 99.0
ERROR_SAMPLES = 20000
MIN_TRIANGLES = 12
# LOD0 is searched for among simplifications of the shell to
# max(SEARCH_BASE, 4 x the ceiling) triangles, until the step between the
# fewest triangles that are within the tolerance and the most that are not
# is under SEARCH_PRECISION. When even the ceiling is not within the
# tolerance, LOD0 is at the ceiling, and the report says how far off it is.
SEARCH_BASE = 30000
SEARCH_PRECISION = 1.08
# LOD1, LOD2, … are LOD0 simplified to their lod_ratios of its triangles,
# but never past their tolerance, as they are seen from farther away:
# LOD_TOLERANCE x LOD0's (or its error, when that is more) over their ratio
# (LOD1 at 1/2, 4 x LOD0's). Close to the triangles where a model's tiny
# tunnels (gaps between planks, slits round staves) stop a collapse, it
# breaks the mesh up instead, far past that tolerance, so the collapse stops
# short of the ratio. When it stops over LOD_SLACK x its target, the LOD is
# made from a coarser shell instead (LOD_SHELL_VOXELS, finest first, only
# those coarser than LOD0's), whose tunnels have closed, if one gets closer
# to the target within the same tolerance; LOD0's UVs are carried over onto
# it (see carry_uvs()), so it still shares LOD0's texture and condition
# mask. When none does (thin cloth perforates in a coarse shell), the LOD
# stays short of its ratio, and the report says so.
LOD_TOLERANCE = 2.0
LOD_SLACK = 1.1
LOD_SHELL_VOXELS = (192, 160, 128, 96, 64)

# Baking.
# The normal map is baked from the shell simplified to this many triangles,
# smooth: its broad forms only.
BROAD_TRIANGLES = 30000
# The cage pushed out from LOD0, and how far the rays reach, as a share of
# the model's size, at least this many times its tolerance.
CAGE = 0.02
RAY = 0.05
RAY_TOLERANCES = 4
BAKE_SAMPLES = 4
UV_ANGLE = 66.0
UV_MARGIN = 0.004
# LOD edges sharper than this are shaded flat.
SHARP_ANGLE = 60.0
# The condition mask's channels are each 1 where the model has the feature.
# Cavity (R): the shell's ambient occlusion (from rays AO_DISTANCE of its size
# long), mapped from CAVITY_RANGE (open to enclosed) to 0..1.
AO_DISTANCE = 0.08
AO_SAMPLES = 16
CAVITY_RANGE = (0.95, 0.55)
# Edges (G): the pointiness of the shell remeshed coarser, EDGE_VOXELS across
# its longest side, mapped from EDGE_RANGE (flat is 0.5) to 0..1.
EDGE_VOXELS = 64
EDGE_RANGE = (0.51, 0.57)
# Metal (B): the raw model's metallic, mapped from METAL_RANGE to 0..1, so
# the noise in the wood drops out.
METAL_RANGE = (0.45, 0.75)

# The workers.
DEFAULT_TIMEOUT_MIN = 30
WATCH_INTERVAL = 0.2


def parse_args(argv=None):
    if argv is None:
        argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--batch", required=True, help="the batch file, e.g. asset_batches/hair_01.json")
    parser.add_argument("--in", dest="raw_dir", help="the raw models (default <$RPG_ASSET_DATA, else asset_runs/>/<batch>/models)")
    parser.add_argument("--images", help="the batch's kept images, for the provenance (default the directory above --in)")
    parser.add_argument("--out", help="where the assets go (default assets/generated/<batch>)")
    parser.add_argument("--manifest", help="the asset manifest to read and write (default tools/asset_manifest.json, "
                                           "and only when --out is the default)")
    parser.add_argument("--yaw-offset", type=float, default=0.0,
                        help="degrees to turn every model about the up axis, on top of the turn it would get")
    parser.add_argument("--blender", help="the Blender that runs the workers (default: this one, else $BLENDER, "
                                          "else blender)")
    parser.add_argument("--max-memory", type=float, default=default_max_memory_gb(),
                        help="stop a worker that uses more than this many GB (default: half the RAM, at most 16)")
    parser.add_argument("--timeout", type=float, default=DEFAULT_TIMEOUT_MIN,
                        help=f"stop a worker after this many minutes (default {DEFAULT_TIMEOUT_MIN})")
    parser.add_argument("--report", help="also write each model's result to this JSON file: {id: {status, reason, "
                                         "lods (triangles), error and tolerance (shares of its size), ceiling, "
                                         "lean (how far a squared-up model's walls and top were and are off "
                                         "upright, square and level at most, in degrees), oval (how oval a rounded-up "
                                         "model's round slices were and are at most, long : short), pieces (how "
                                         "many pieces its shell is in), fragments (how many pieces were dropped, and "
                                         "their share of the area: dropped, dropped_area), shadows (how many cast "
                                         "shadows were dropped from its base, how many of them were fused to it, "
                                         "and their share of the area: dropped, fused, dropped_area), bounds (each "
                                         "value's bound, for the triage app), seconds (how long its cleanup took; "
                                         "asset_queue.py record-session reads it)}}. The same is kept in "
                                         f"<out>/{REPORT_NAME}, merged with earlier runs'")
    parser.add_argument("--dry-run", action="store_true", help="validate and print the plan; write nothing")
    asset_manifest.add_arguments(parser)
    return parser.parse_args(argv)


def default_max_memory_gb():
    try:
        with open("/proc/meminfo") as f:
            for line in f:
                if line.startswith("MemTotal:"):
                    return round(min(16.0, int(line.split()[1]) / 1e6 / 2), 1)
    except OSError:
        pass
    return 8.0


def raw_models(batch, raw_dir):
    """{stem: (image, raw path)} for every raw model in [raw_dir]; exits when
    one is not an image of the batch."""
    if not os.path.isdir(raw_dir):
        return {}
    found, stray = {}, []
    for name in sorted(os.listdir(raw_dir)):
        if not name.endswith(".glb"):
            continue
        stem = name[:-len(".glb")]
        image = batch.image(stem)
        # A texture kind's image (bark, a leaf cluster) is never a model.
        if image is None or batch.config.makes(image["asset"]["kind"]) != "model":
            stray.append(name)
        else:
            found[stem] = (image, os.path.join(raw_dir, name))
    if stray:
        sys.exit(f"{PROG}: {raw_dir}: not models of batch {batch.name}: {', '.join(stray)}")
    return {image["stem"]: found[image["stem"]] for image in batch.images() if image["stem"] in found}


def settings(batch, image, yaw_offset):
    asset = image["asset"]
    kind = batch.config.kinds[asset["kind"]]
    framing = batch.config.framings[asset["framing"]]
    return {
        "kind": asset["kind"],
        "ceiling": asset.get("triangles", kind["triangles"]),
        "lod_ratios": kind["lod_ratios"],
        "tolerance": kind["tolerance"],
        "texture_size": kind["texture_size"],
        "size_m": asset.get("size_m", kind["size_m"]),
        "origin": kind["origin"],
        "square_up": bool(kind.get("square_up", False)),
        "round_up": bool(kind.get("round_up", False)),
        "ghost": bool(kind.get("ghost", False)),
        "bust": bool(kind.get("bust", False)),
        "yaw_deg": FACING_DEG + framing["view_yaw_deg"] + yaw_offset,
        "facing_deg": FACING_DEG + yaw_offset,
        "pitch_deg": framing.get("view_pitch_deg", 0),
    }


def outputs(out_dir, stem):
    """The files a model's asset is, by role (see SUFFIXES): the .glb, the
    albedo and the normal map it references, and the condition mask."""
    return {role: os.path.join(out_dir, stem + suffix) for role, suffix in SUFFIXES.items()}


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def provenance(batch, image, images_dir):
    """What the asset was made from, for its manifest entries: the batch,
    the asset's id, the variant and the source image's sha256; None when
    the image is not in [images_dir]."""
    path = os.path.join(images_dir, image["stem"] + ".png")
    if not os.path.exists(path):
        return None
    return {"batch": batch.name, "id": image["asset"]["id"], "variant": image["variant"], "image_sha256": sha256(path)}


# --- The workers ------------------------------------------------------------------


def find_blender(args):
    if args.blender:
        return args.blender
    try:
        import bpy
        return bpy.app.binary_path
    except ImportError:
        return os.environ.get("BLENDER") or shutil.which("blender") or "blender"


def group_rss(pgid):
    """The resident memory, in bytes, of every process in the process group
    [pgid] (a worker and anything it started); 0 where /proc can't tell."""
    total = 0
    try:
        pids = [name for name in os.listdir("/proc") if name.isdigit()]
    except OSError:
        return 0
    for pid in pids:
        try:
            with open(f"/proc/{pid}/stat") as f:
                stat = f.read()
            # The fields after the command name, which is in parentheses.
            fields = stat[stat.rindex(")") + 2:].split()
            if int(fields[2]) != pgid:
                continue
            with open(f"/proc/{pid}/statm") as f:
                total += int(f.read().split()[1]) * os.sysconf("SC_PAGE_SIZE")
        except (OSError, ValueError, IndexError):
            continue
    return total


def run_worker(blender, job_path, log_path, max_bytes, timeout_s):
    """Runs one worker, in its own process group, and stops it when it goes
    over [max_bytes] or [timeout_s]. Returns (exit code, why it was
    stopped or None, its peak memory in bytes)."""
    cmd = [blender, "--background", "--factory-startup", "--python-exit-code", "1",
           "--python", os.path.abspath(__file__), "--", "--worker", job_path]
    start, peak, stopped = time.monotonic(), 0, None
    with open(log_path, "w") as log:
        proc = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        while proc.poll() is None:
            rss = group_rss(proc.pid)
            peak = max(peak, rss)
            if rss > max_bytes:
                stopped = f"stopped: it used more than {max_bytes / 1e9:.1f} GB of memory"
            elif time.monotonic() - start > timeout_s:
                stopped = f"stopped: it ran longer than {timeout_s / 60:.0f} minutes"
            if stopped:
                try:
                    os.killpg(proc.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                break
            time.sleep(WATCH_INTERVAL)
        proc.wait()
    return proc.returncode, stopped, peak


def tail(path, lines=15):
    try:
        with open(path, errors="replace") as f:
            return f.read().splitlines()[-lines:]
    except OSError:
        return []


def clean_in_worker(blender, job, scratch, args):
    """Cleans one model up in its own Blender; returns its result (see
    worker_main())."""
    name = job["name"]
    job_path = os.path.join(scratch, name + ".job.json")
    job["result"] = os.path.join(scratch, name + ".result.json")
    log_path = os.path.join(scratch, name + ".log")
    with open(job_path, "w") as f:
        json.dump(job, f)
    code, stopped, peak = run_worker(blender, job_path, log_path, args.max_memory * 1e9, args.timeout * 60)
    result = None
    if os.path.exists(job["result"]):
        with open(job["result"]) as f:
            result = json.load(f)
    if stopped or code != 0 or result is None:
        reason = stopped or (result or {}).get("reason") or f"the worker exited with status {code}"
        return {"status": "error", "reason": reason, "lines": (result or {}).get("lines", []),
                "log": tail(log_path), "peak": peak}
    result["peak"] = peak
    return result


def main():
    args = parse_args()
    batch = batches.load_or_exit(PROG, args.batch)
    raw_dir = os.path.abspath(args.raw_dir or os.path.join(batches.DEFAULT_OUT, batch.name, batches.MODELS))
    images_dir = os.path.abspath(args.images or os.path.dirname(raw_dir))
    default_out = os.path.join(GENERATED, batch.name)
    out_dir = os.path.abspath(args.out or default_out)
    raws = raw_models(batch, raw_dir)
    print(f"{PROG}: {batches.summary(batch)}; {len(raws)} raw models in {raw_dir}")
    files = {stem: outputs(out_dir, stem) for stem in raws}
    if out_dir == default_out or args.manifest:
        manifest = asset_manifest.Manifest(args.manifest or asset_manifest.PATH)
        owned = {stem: [asset_manifest.res_path(path) for path in paths.values()] for stem, paths in files.items()}
        if not owned and args.only:
            sys.exit(f"{PROG}: no raw model for {', '.join(args.only)} in {raw_dir}")
        build = manifest.select(PROG, owned, args) if owned else []
    else:
        manifest = None
        unknown = [stem for stem in args.only if stem not in raws]
        if unknown:
            sys.exit(f"{PROG}: no raw model for {', '.join(unknown)} in {raw_dir}")
        build = [stem for stem in raws if stem in args.only or not args.only]
    sources = {}
    for stem in build:
        image, _path = raws[stem]
        s = settings(batch, image, args.yaw_offset)
        print(f"  {stem} ({s['kind']}): LOD0 within {s['tolerance'] * 100:g}% of its size, at most {s['ceiling']} "
              f"triangles, LODs {s['lod_ratios']} of it; {s['texture_size']} px textures, {s['size_m']} m, "
              f"origin at the {s['origin']}, turned {s['yaw_deg']:g} deg -> {files[stem]['glb']}")
        if manifest is not None:
            sources[stem] = provenance(batch, image, images_dir)
            if sources[stem] is None:
                sys.exit(f"{PROG}: {stem}: no source image {os.path.join(images_dir, stem + '.png')}; the manifest "
                         "records its sha256 so the asset can be made again (give its directory with --images)")
    if args.dry_run:
        if not raws:
            print(f"{PROG}: no raw models yet: run images_to_3d.py and fetch its models/ first")
        print(f"{PROG}: dry run; nothing written")
        return 0
    blender = find_blender(args)
    failed, foliage, report = [], [], {}
    with tempfile.TemporaryDirectory(prefix="cleanup_generated_") as scratch:
        for stem in build:
            image, path = raws[stem]
            job = dict(files[stem], name=stem, raw=path, settings=settings(batch, image, args.yaw_offset))
            started = time.monotonic()
            result = clean_in_worker(blender, job, scratch, args)
            report[stem] = {key: result.get(key) for key in ("status", "reason", "lods", "error", "lean", "oval",
                                                             "pieces", "fragments", "shadows")}
            report[stem].update(tolerance=job["settings"]["tolerance"], ceiling=job["settings"]["ceiling"],
                                bounds=REPORT_BOUNDS)
            report[stem]["seconds"] = round(time.monotonic() - started, 1)
            took = f"{report[stem]['seconds']:.0f} s, {result['peak'] / 1e9:.1f} GB at most"
            for line in result.get("lines", []):
                print(line)
            if result["status"] == "ok":
                print(f"  ({took})")
                if manifest is not None:
                    manifest.record([asset_manifest.res_path(file) for file in files[stem].values()],
                                    asset_manifest.tool_path(__file__), sources[stem])
            elif result["status"] == "foliage":
                foliage.append(stem)
                print(f"{stem}: needs a foliage approach, not cleaned up: {result['reason']} ({took})")
            else:
                failed.append(stem)
                print(f"{stem}: FAILED: {result['reason']} ({took})")
                for line in result.get("log", []):
                    print(f"  | {line}")
    if args.report:
        with open(args.report, "w") as f:
            json.dump(report, f, indent=1, sort_keys=True)
    if report:
        keep_report(out_dir, report)
    done = len(build) - len(failed) - len(foliage)
    print(f"{PROG}: {done} of {len(build)} cleaned up" + (f"; {len(foliage)} need a foliage approach "
          f"({', '.join(foliage)})" if foliage else "") + (f"; {len(failed)} failed ({', '.join(failed)})"
                                                            if failed else ""))
    return 1 if failed else 0


def keep_report(out_dir, report):
    """Merges [report] into <out_dir>/REPORT_NAME, the report kept beside
    the assets: a model this run cleaned up gets its new result, the others
    keep theirs."""
    path = os.path.join(out_dir, REPORT_NAME)
    kept = {}
    if os.path.exists(path):
        try:
            with open(path) as f:
                kept = json.load(f)
        except (OSError, ValueError):
            kept = {}
        if not isinstance(kept, dict):
            kept = {}
    kept.update(report)
    os.makedirs(out_dir, exist_ok=True)
    with open(path, "w") as f:
        json.dump(kept, f, indent=1, sort_keys=True)
        f.write("\n")


def glb_with_external_images(gltf_path, glb_path, albedo, normal):
    """Packs the glTF Separate export [gltf_path] (its JSON and its one
    .bin) into the .glb [glb_path], with its material's base colour and
    normal textures pointing at the files [albedo] and [normal] by their
    names (they are beside the .glb) instead of embedding them. Raises when
    the export has another image or buffer than those."""
    with open(gltf_path) as f:
        gltf = json.load(f)
    if len(gltf.get("buffers", [])) != 1 or len(gltf.get("materials", [])) != 1:
        raise RuntimeError(f"{gltf_path}: expected one buffer and one material, got "
                           f"{len(gltf.get('buffers', []))} and {len(gltf.get('materials', []))}")
    material = gltf["materials"][0]
    slots = {"albedo": material.get("pbrMetallicRoughness", {}).get("baseColorTexture"),
             "normal": material.get("normalTexture")}
    uris = {}
    for role, path in (("albedo", albedo), ("normal", normal)):
        if slots[role] is None:
            raise RuntimeError(f"{gltf_path}: the material has no {role} texture")
        uris[gltf["textures"][slots[role]["index"]]["source"]] = os.path.basename(path)
    if sorted(uris) != list(range(len(gltf.get("images", [])))):
        raise RuntimeError(f"{gltf_path}: images {gltf.get('images')} are not just the albedo and the normal map")
    for index, uri in uris.items():
        image = gltf["images"][index]
        image.pop("bufferView", None)
        image["uri"] = uri
        image["mimeType"] = "image/png"
    buffer = gltf["buffers"][0]
    with open(os.path.join(os.path.dirname(gltf_path), urllib.parse.unquote(buffer.pop("uri"))), "rb") as f:
        data = f.read()
    if len(data) != buffer["byteLength"]:
        raise RuntimeError(f"{gltf_path}: its .bin is {len(data)} bytes, not {buffer['byteLength']}")
    text = json.dumps(gltf, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    data += b"\0" * (-len(data) % 4)
    chunks = struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(data), 0x004E4942) + data
    with open(glb_path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + len(chunks)) + chunks)


# --- Blender (in a worker) --------------------------------------------------------


def worker_main(job_path):
    """Cleans the model [job_path] names up and writes its result: {status:
    ok, foliage or error, reason, lines (the report)}."""
    with open(job_path) as f:
        job = json.load(f)
    try:
        import bpy
        result = clean(bpy, job)
    except Exception:
        result = {"status": "error", "reason": traceback.format_exc().strip().splitlines()[-1],
                  "lines": traceback.format_exc().strip().splitlines()}
    with open(job["result"], "w") as f:
        json.dump(result, f)
    return 0 if result["status"] != "error" else 1


def triangles(obj):
    return sum(len(poly.vertices) - 2 for poly in obj.data.polygons)


def select_only(bpy, objects, active):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = active


def points(obj):
    import numpy

    co = numpy.zeros(len(obj.data.vertices) * 3)
    obj.data.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def extent(obj):
    """The size of [obj]'s mesh along x, y and z, measured from its vertices
    (obj.dimensions can be stale until the view layer updates)."""
    co = points(obj)
    return co.max(axis=0) - co.min(axis=0)


def import_raw(bpy, path):
    """The raw model's meshes, joined into one object with its transforms
    applied and its vertices welded; everything else it brought is
    deleted."""
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"{path} has no mesh")
    select_only(bpy, meshes, meshes[0])
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    for obj in [obj for obj in bpy.context.scene.objects if obj.type != "MESH"]:
        bpy.data.objects.remove(obj, do_unlink=True)
    select_only(bpy, meshes, meshes[0])
    if len(meshes) > 1:
        bpy.ops.object.join()
    raw = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    weld(raw)
    return raw


def weld(obj):
    """Merges the vertices glTF split along UV seams and hard normals, so
    the surface is connected again. UVs are per corner, so they survive."""
    import bmesh

    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    bmesh.ops.remove_doubles(mesh, verts=mesh.verts[:], dist=WELD * (max(extent(obj)) or 1.0))
    mesh.to_mesh(obj.data)
    mesh.free()


def face_sample(obj, count, rng):
    """[count] face normals of [obj], picked by area."""
    import numpy

    n = len(obj.data.polygons)
    normals = numpy.zeros(n * 3)
    obj.data.polygons.foreach_get("normal", normals)
    areas = numpy.zeros(n)
    obj.data.polygons.foreach_get("area", areas)
    picked = rng.choice(n, count, p=areas / areas.sum())
    return normals.reshape(-1, 3)[picked]


def support_up(bpy, obj, rng):
    """The up direction of the flat face [obj] rests on (see SUPPORT_SHARE),
    and that face's share of its convex hull's area; (None, share) when it
    has none."""
    import bmesh
    import numpy
    from mathutils import Vector

    co = points(obj)
    if len(co) > HULL_POINTS:
        co = co[rng.choice(len(co), HULL_POINTS, replace=False)]
    mesh = bmesh.new()
    for p in co:
        mesh.verts.new(p)
    bmesh.ops.convex_hull(mesh, input=mesh.verts[:])
    centre = Vector(co.mean(axis=0))
    normals, areas = [], []
    for face in mesh.faces:
        normal = face.normal.copy()
        if normal.dot(face.calc_center_median() - centre) < 0:
            normal.negate()
        normals.append(normal)
        areas.append(face.calc_area())
    mesh.free()
    normals, areas = numpy.array(normals), numpy.array(areas)
    total = areas.sum()
    down = normals[:, 2] <= -math.cos(math.radians(MAX_TILT_DEG))
    if not down.any() or total <= 0:
        return None, 0.0
    candidates, near = normals[down], areas[down]
    same = candidates @ candidates.T >= math.cos(math.radians(SUPPORT_ANGLE_DEG))
    cluster = (same * near[None, :]).sum(axis=1)
    best = int(numpy.argmax(cluster))
    share = float(cluster[best] / total)
    if share < SUPPORT_SHARE:
        return None, share
    members = same[best]
    mean = (candidates[members] * near[members, None]).sum(axis=0)
    return -Vector(mean).normalized(), share


def wall_turn(normals):
    """The turn about Z, in degrees from -45 to 45, that lines [normals]'
    walls (the faces that are near vertical) up with the axes best, and
    whether the walls make that clear (see WALL_CLARITY)."""
    import numpy

    walls = normals[numpy.abs(normals[:, 2]) < 0.5]
    if len(walls) < 100:
        return 0.0, False
    weight = numpy.hypot(walls[:, 0], walls[:, 1])
    harmonic = numpy.sum(weight * numpy.exp(4j * numpy.arctan2(walls[:, 1], walls[:, 0]))) / numpy.sum(weight)
    turn = -math.degrees(numpy.angle(harmonic)) / 4
    return float(turn), bool(abs(harmonic) >= WALL_CLARITY)


def kd_tree(co):
    """A KD-tree of the points [co]."""
    from mathutils.kdtree import KDTree

    tree = KDTree(len(co))
    for i, p in enumerate(co):
        tree.insert(p, i)
    tree.balance()
    return tree


def mirror_misfit(co, keep=1.0):
    """The misfit of the points [co] to their mirror image: a function of
    an angle (degrees from +X) that says how far MIRROR_QUERIES of them,
    mirrored in the vertical plane through their centroid whose normal is
    at that angle, are from the nearest of them, on average over the
    [keep] of them that are nearest, as a share of their size."""
    import numpy

    rng = numpy.random.default_rng(0)
    size = float((co.max(axis=0) - co.min(axis=0)).max()) or 1.0
    centre = co.mean(axis=0)
    tree = kd_tree(co)
    queries = co[rng.choice(len(co), min(MIRROR_QUERIES, len(co)), replace=False)] - centre
    count = max(1, int(round(keep * len(queries))))

    def misfit(degrees):
        normal = numpy.array([math.cos(math.radians(degrees)), math.sin(math.radians(degrees)), 0.0])
        mirrored = queries - 2 * (queries @ normal)[:, None] * normal[None, :] + centre
        distances = numpy.sort([tree.find(p)[2] for p in mirrored])
        return float(distances[:count].mean() / size)

    return misfit


def mirror_turn(co):
    """The turn about Z, in degrees from -45 to 45, that lines the vertical
    mirror plane that maps the points [co] onto themselves best up with
    the axes; whether that symmetry is clear (see MIRROR_CLARITY); and how
    far the mirrored points are from the rest, as a share of their size."""
    import numpy

    misfit = mirror_misfit(co)
    coarse = {a: misfit(a) for a in numpy.arange(0.0, 180.0, MIRROR_STEP_DEG)}
    best = min(coarse, key=coarse.get)
    fine = {a: misfit(a) for a in numpy.arange(best - MIRROR_STEP_DEG, best + MIRROR_STEP_DEG + 1e-9,
                                                 MIRROR_FINE_DEG)}
    best = min(fine, key=fine.get)
    fit, median = fine[best], float(numpy.median(list(coarse.values())))
    turn = -((best + 45.0) % 90.0 - 45.0)
    return float(turn), bool(fit <= MIRROR_FIT and fit <= (1 - MIRROR_CLARITY) * median), fit


def turn_matrix(degrees):
    """The 3 x 3 matrix of a turn of [degrees] about Z."""
    import numpy

    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return numpy.array([[c, -s, 0.0], [s, c, 0.0], [0.0, 0.0, 1.0]])


def mannequin_bust():
    """The mannequin bust (BUST_REFERENCE): its points, facing -Y, as an
    (n, 3) array."""
    import numpy

    with open(BUST_REFERENCE) as f:
        return numpy.array(json.load(f)["points"], dtype=float)


def register_bust(tree, co, bust, yaw):
    """How well the mannequin [bust], turned to face as [co] does when [co]
    is turned [yaw] degrees about Z, fits the points [co] (in [tree]),
    scaled and moved to fit best (see BUST_REFERENCE): how far its kept
    points are from them, on average, as a share of its size."""
    import numpy

    placed = bust @ turn_matrix(-yaw).T
    scale, centre = float((co.max(axis=0) - co.min(axis=0)).max()) or 1.0, co.mean(axis=0)
    keep = max(3, int(round(BUST_KEEP * len(bust))))

    def kept():
        """The kept points of the bust, the nearest points of [co] to them
        and how far those are."""
        found = [tree.find(p) for p in centre + scale * placed]
        distance = numpy.array([item[2] for item in found])
        nearest = numpy.argsort(distance)[:keep]
        return placed[nearest], numpy.array([found[i][0] for i in nearest]), distance[nearest]

    for _ in range(BUST_ITERATIONS):
        points, near, _ = kept()
        p0, q0 = points - points.mean(axis=0), near - near.mean(axis=0)
        new_scale = max(float((p0 * q0).sum() / (p0 * p0).sum()), 1e-9)
        new_centre = near.mean(axis=0) - new_scale * points.mean(axis=0)
        settled = (abs(new_scale - scale) <= BUST_SETTLE * scale
                   and float(numpy.abs(new_centre - centre).max()) <= BUST_SETTLE * scale)
        scale, centre = new_scale, new_centre
        if settled:
            break
    return float(kept()[2].mean() / scale)


def bust_turn(co, s):
    """The turn about Z, in degrees, that makes the mannequin bust whose
    surface the points [co] are on (its pitch undone) face the front (see
    BUST_REFERENCE), and a line saying how it was found."""
    import numpy

    offset = s["facing_deg"] - FACING_DEG
    view = s["yaw_deg"] - offset
    tree = kd_tree(co)
    bust = mannequin_bust()
    misfit = mirror_misfit(co, BUST_MIRROR_KEEP)
    sides = []
    for start in (view, 2 * FACING_DEG - view):
        # The front of a bust turned by [a] is its mirror plane whose
        # normal is at -[a] from +X.
        coarse = {a: misfit(-a) for a in numpy.arange(start - BUST_WINDOW_DEG, start + BUST_WINDOW_DEG + 1e-9,
                                                      MIRROR_STEP_DEG)}
        best = min(coarse, key=coarse.get)
        fine = {a: misfit(-a) for a in numpy.arange(best - MIRROR_STEP_DEG, best + MIRROR_STEP_DEG + 1e-9,
                                                    MIRROR_FINE_DEG)}
        best = min(fine, key=fine.get)
        clear = abs(best - start) < BUST_WINDOW_DEG - MIRROR_STEP_DEG and fine[best] <= MIRROR_FIT
        yaw = float(best) if clear else start
        sides.append((register_bust(tree, co, bust, yaw), yaw, start, clear, fine[best]))
    (fit, yaw, start, clear, mirror), (other_fit, other, *_) = sorted(sides)
    found = (f"the mannequin bust fits it {fit * 100:.2f}% of its size off, turned {yaw:.1f} deg, and "
             f"{other_fit * 100:.2f}% turned {other:.1f} deg, the other way")
    if clear:
        how = f"its mirror plane nearest {start:g} deg, {mirror * 100:.1f}% of its size off; {found}"
    else:
        grid = {a: register_bust(tree, co, bust, a)
                for a in numpy.arange(start - BUST_WINDOW_DEG, start + BUST_WINDOW_DEG + 1e-9, BUST_GRID_DEG)}
        yaw = float(min(grid, key=grid.get))
        how = (f"no clear mirror plane within {BUST_WINDOW_DEG:g} deg of {start:g} ({mirror * 100:.1f}% of its size "
               f"off at best), so the turn there that fits the mannequin bust best, {grid[yaw] * 100:.2f}% of its "
               f"size off; {found}")
    turn = yaw % 360.0 + offset
    return turn, f"turned {turn:.1f} deg (a mannequin bust: {how}; the view's would be {s['yaw_deg']:g})"


def orient(bpy, obj, s):
    """The rotation that turns [obj] upright and to face -Y, a line saying
    how it was found, and whether it has clear walls (see WALL_CLARITY)."""
    import numpy
    from mathutils import Matrix, Vector

    rng = numpy.random.default_rng(0)
    how = []
    rotation = Matrix.Identity(3)
    if s["origin"] == "base" and s["ghost"]:
        rotation = Matrix.Rotation(math.radians(s["pitch_deg"]), 3, "X")
        how.append(f"a ghost garment, held upright by its invisible body, so not stood on its hem: the view's "
                   f"pitch ({s['pitch_deg']:g} deg) is undone")
    elif s["origin"] == "base" and s["bust"]:
        rotation = Matrix.Rotation(math.radians(s["pitch_deg"]), 3, "X")
        how.append(f"a mannequin bust, so not stood on the cut across its chest: the view's pitch "
                   f"({s['pitch_deg']:g} deg) is undone")
    elif s["origin"] == "base":
        up, share = support_up(bpy, obj, rng)
        if up is not None:
            rotation = up.rotation_difference(Vector((0, 0, 1))).to_matrix()
            tilt = math.degrees(up.angle(Vector((0, 0, 1))))
            how.append(f"upright on its base ({share * 100:.0f}% of its hull; tilted {tilt:.1f} deg)")
        else:
            rotation = Matrix.Rotation(math.radians(s["pitch_deg"]), 3, "X")
            how.append(f"no flat base ({share * 100:.1f}% of its hull), so the view's pitch "
                       f"({s['pitch_deg']:g} deg) is undone")
    if s["bust"]:
        yaw, line = bust_turn(numpy.array(surface_points(obj, MIRROR_SAMPLES, rng)) @ numpy.array(rotation).T, s)
        how.append(line)
        return Matrix.Rotation(math.radians(yaw), 3, "Z") @ rotation, "; ".join(how), False
    normals = face_sample(obj, ORIENT_SAMPLES, rng) @ numpy.array(rotation).T
    facing = s["facing_deg"]
    t = math.radians(facing)
    turned = numpy.stack([normals[:, 0] * math.cos(t) - normals[:, 1] * math.sin(t),
                          normals[:, 0] * math.sin(t) + normals[:, 1] * math.cos(t), normals[:, 2]], axis=1)
    snap, clear = wall_turn(turned)
    walls = clear
    if clear:
        yaw = facing + snap
        how.append(f"turned {yaw:.1f} deg (the wall that faced the camera most squarely to the front; "
                   f"the view's would be {s['yaw_deg']:g})")
    else:
        co = numpy.array(surface_points(obj, MIRROR_SAMPLES, rng)) @ numpy.array(rotation).T
        co = co @ numpy.array(Matrix.Rotation(t, 3, "Z")).T
        snap, clear, fit = mirror_turn(co)
        if clear:
            yaw = facing + snap
            how.append(f"turned {yaw:.1f} deg (no clear walls; its mirror plane lined up with the front, "
                       f"{fit * 100:.1f}% of its size off; the view's would be {s['yaw_deg']:g})")
        else:
            yaw = s["yaw_deg"]
            how.append(f"turned {yaw:.1f} deg (the view's; no clear walls or mirror plane, "
                       f"{fit * 100:.1f}% of its size off)")
    return Matrix.Rotation(math.radians(yaw), 3, "Z") @ rotation, "; ".join(how), walls


def normalise(obj, rotation, s):
    """Turns [obj] by [rotation], scales it to size_m and moves its origin
    to the base or centre of its bounding box, all applied to the mesh."""
    from mathutils import Matrix, Vector

    obj.data.transform(rotation.to_4x4())
    co = points(obj)
    low, high = Vector(co.min(axis=0)), Vector(co.max(axis=0))
    scale = s["size_m"] / max(high - low)
    pivot = (low + high) / 2
    if s["origin"] == "base":
        pivot.z = low.z
    obj.data.transform(Matrix.Scale(scale, 4) @ Matrix.Translation(-pivot))
    obj.data.update()


# The sides square_up() looks for walls on, and the axis each faces.
SIDES = {"+x": (1.0, 0.0, 0.0), "-x": (-1.0, 0.0, 0.0), "+y": (0.0, 1.0, 0.0), "-y": (0.0, -1.0, 0.0),
         "top": (0.0, 0.0, 1.0)}


def flat_region(p, n, axis, size, among):
    """The dominant flat region of the surface samples [p] (points) and [n]
    (their normals) facing [axis], of those the mask [among] keeps (see
    SQUARE_SAMPLES): (its plane's unit normal, facing [axis], its offset
    along that normal, and a mask of the samples on it), or None when there
    is none."""
    import numpy

    axis = numpy.array(axis)
    facing = among & (n @ axis >= math.cos(math.radians(SQUARE_NORMAL_DEG)))
    if facing.sum() < SQUARE_MIN_POINTS:
        return None
    depth = p[facing] @ axis
    bins = max(1, int(math.ceil((depth.max() - depth.min()) / (SQUARE_FIT * size))))
    counts, edges = numpy.histogram(depth, bins)
    best = int(numpy.argmax(counts))
    normal, offset = axis, (edges[best] + edges[best + 1]) / 2
    for reach in (3.0, 2.0, 1.0, 1.0, 1.0):
        on = facing & (numpy.abs(p @ normal - offset) < reach * SQUARE_FIT * size)
        if on.sum() < SQUARE_MIN_POINTS:
            return None
        centre = p[on].mean(axis=0)
        normal = numpy.linalg.svd(p[on] - centre, full_matrices=False)[2][2]
        if normal @ axis < 0:
            normal = -normal
        offset = float(centre @ normal)
    return normal, offset, on


def filled(co):
    """The share of the cells of a SQUARE_GRID x SQUARE_GRID grid over the
    rectangle the 2D points [co] span that hold one of them."""
    import numpy

    low, high = co.min(axis=0), co.max(axis=0)
    cells = numpy.minimum((co - low) / numpy.maximum(high - low, 1e-9) * SQUARE_GRID, SQUARE_GRID - 1).astype(int)
    return len(numpy.unique(cells[:, 0] * SQUARE_GRID + cells[:, 1])) / SQUARE_GRID ** 2


def square_planes(obj, rng):
    """The walls and the top of [obj] that square_up() straightens (see
    SQUARE_SAMPLES): {side: (unit normal, offset, the mean of its samples)}
    for the sides of SIDES that have one; the lean of each, in degrees:
    {side: lean}, a wall's signed (+ when it moves towards +x or +y as it
    rises), the top's from level; and each wall's turn from its axis in
    plan, in degrees: {side: turn}, signed (+ when it moves towards +x or
    +y along the other axis)."""
    import numpy

    p, n = surface_samples(obj, SQUARE_SAMPLES, rng)
    low, high = p.min(axis=0), p.max(axis=0)
    size = float((high - low).max())
    # How far each sample is from the middle of the box towards each side,
    # as a share of the way.
    out = (p - (low + high) / 2) / numpy.maximum((high - low) / 2, 1e-9)
    planes, leans, turns = {}, {}, {}
    for side, axis in SIDES.items():
        if side == "top":
            among = p[:, 2] >= low[2] + SQUARE_TOP * (high - low)[2]
        else:
            among = out @ numpy.array(axis) >= 1 - SQUARE_OUTER
        found = flat_region(p, n, axis, size, among)
        if found is None:
            continue
        normal, offset, on = found
        span = p[on].max(axis=0) - p[on].min(axis=0)
        turn = 0.0
        if side == "top":
            lean = math.degrees(math.acos(min(1.0, normal[2])))
            ok = (span[0] >= SQUARE_SPAN * (high - low)[0] and span[1] >= SQUARE_SPAN * (high - low)[1]
                  and filled(p[on][:, :2]) >= SQUARE_FILL)
        else:
            k = 0 if side[1] == "x" else 1
            lean = math.degrees(math.atan(-normal[2] / normal[k]))
            turn = math.degrees(math.atan(-normal[1 - k] / normal[k]))
            ok = span[2] >= SQUARE_SPAN * (high - low)[2] and filled(p[on][:, [1 - k, 2]]) >= SQUARE_FILL
        if ok and max(abs(lean), abs(turn)) <= SQUARE_MAX_DEG:
            planes[side] = (normal, offset, p[on].mean(axis=0))
            leans[side] = lean
            if side != "top":
                turns[side] = turn
    return planes, leans, turns


def straightened(co, planes):
    """The points [co] moved so that the walls and the top in [planes] (see
    square_planes()) are upright, square and level (see SQUARE_SAMPLES)."""
    import numpy

    before = co
    co = co.copy()
    base = co[:, 2].min()
    for k, pair in enumerate((("+x", "-x"), ("+y", "-y"))):
        walls = [side for side in pair if side in planes]
        if not walls:
            continue
        other = 1 - k
        reference = sum(planes[side][2] for side in walls) / len(walls)

        def place(side, at):
            """Where the wall [side] is along axis k at the points [at]
            (along the other axis and up)."""
            normal, offset, _ = planes[side]
            return (offset - normal[other] * at[..., other] - normal[2] * at[..., 2]) / normal[k]

        if len(walls) == 2:
            a, b = place(pair[1], before), place(pair[0], before)
            a0, b0 = place(pair[1], reference), place(pair[0], reference)
            co[:, k] = a0 + (before[:, k] - a) * (b0 - a0) / (b - a)
        else:
            co[:, k] = before[:, k] - (place(walls[0], before) - place(walls[0], reference))
    if "top" in planes:
        normal, offset, middle = planes["top"]
        top = (offset - normal[0] * before[:, 0] - normal[1] * before[:, 1]) / normal[2]
        co[:, 2] = base + (before[:, 2] - base) * (middle[2] - base) / numpy.maximum(top - base, 1e-9)
    return co


def square_up(obj, s, walls):
    """Squares [obj] up (see SQUARE_SAMPLES) when its kind asks for it and
    it has clear [walls], and scales it back to size; returns a line saying
    what it did, or None for a kind that isn't squared up, and how far its
    walls and top were and are off upright, square and level at most, in
    degrees (or None). It is never left further off than it was."""
    import numpy
    from mathutils import Matrix

    if not s["square_up"]:
        return None, None
    if not walls:
        return "  not squared up: no clear walls", None

    def measured():
        return square_planes(obj, numpy.random.default_rng(SQUARE_SEED))

    def most(*angles):
        return max((abs(angle) for found in angles for angle in found.values()), default=0.0)

    planes, leaned, turned = measured()
    if not planes:
        return (f"  not squared up: no solid wall that spans {SQUARE_SPAN * 100:g}% of its height and leans at "
                f"most {SQUARE_MAX_DEG:g} deg, nor a flat top"), None
    start = points(obj)
    best, best_co, leans = most(leaned, turned), start, leaned
    for _ in range(SQUARE_PASSES):
        co = straightened(points(obj), planes)
        obj.data.vertices.foreach_set("co", co.ravel())
        obj.data.update()
        planes, now_leans, now_turns = measured()
        if most(now_leans, now_turns) < best:
            best, best_co, leans = most(now_leans, now_turns), co, now_leans
    obj.data.vertices.foreach_set("co", best_co.ravel())
    obj.data.update()
    normalise(obj, Matrix.Identity(3), s)

    def listed(angles):
        return ", ".join(f"{side} {angle:+.1f}" if side != "top" else f"top {angle:.1f}"
                         for side, angle in angles.items())

    before = (f"it leaned {most(leaned):.1f} deg at most ({listed(leaned)}), its walls turned "
              f"{most(turned):.1f} deg at most from square in plan")
    lean = [round(most(leaned, turned), 2), round(best, 2)]
    if best_co is start:
        return (f"  not squared up: {before}; none of {SQUARE_PASSES} passes brought it nearer square, so it is "
                f"left as it was"), lean
    return f"  squared up: {before}; now {best:.1f} deg at most ({listed(leans)})", lean


def slice_outline(xy, centre):
    """The outline of the 2D points [xy] seen from [centre]: the farthest of
    them in each of ROUND_BINS directions, in order round it, and how many
    directions have none."""
    import numpy

    d = xy - centre
    r = numpy.hypot(d[:, 0], d[:, 1])
    bins = ((numpy.arctan2(d[:, 1], d[:, 0]) + math.pi) / (2 * math.pi) * ROUND_BINS).astype(int) % ROUND_BINS
    order = numpy.lexsort((r, bins))
    last = numpy.r_[bins[order][1:] != bins[order][:-1], True]
    farthest = order[last]
    return xy[farthest], ROUND_BINS - len(farthest)


def area_moments(poly):
    """The area, centroid and central second moments (per unit area, a 2 x 2
    matrix) of the closed polygon [poly]."""
    import numpy

    x, y = poly[:, 0], poly[:, 1]
    x1, y1 = numpy.roll(x, -1), numpy.roll(y, -1)
    c = x * y1 - x1 * y
    area = c.sum() / 2
    cx = ((x + x1) * c).sum() / (6 * area)
    cy = ((y + y1) * c).sum() / (6 * area)
    ixx = ((x * x + x * x1 + x1 * x1) * c).sum() / 12 / area - cx * cx
    iyy = ((y * y + y * y1 + y1 * y1) * c).sum() / 12 / area - cy * cy
    ixy = ((x * y1 + 2 * x * y + 2 * x1 * y1 + x1 * y) * c).sum() / 24 / area - cx * cy
    return abs(area), numpy.array([cx, cy]), numpy.array([[ixx, ixy], [ixy, iyy]])


def round_slices(p):
    """The ellipses of the ROUND_SLICES horizontal slices of the surface
    samples [p] (see ROUND_SAMPLES): for each slice, its middle's height
    (z) and, when it has the points, its centre, its outline's moments, its
    ratio (long : short), its long axis (a unit 2D vector), how far its
    outline is off the ellipse (fit; None when a direction is empty), and
    whether it is round or oval (round)."""
    import numpy

    low, high = p.min(axis=0), p.max(axis=0)
    height = high[2] - low[2]
    found = []
    for i in range(ROUND_SLICES):
        z = low[2] + (i + 0.5) / ROUND_SLICES * height
        xy = p[numpy.abs(p[:, 2] - z) <= ROUND_BAND * height][:, :2]
        item = {"z": float(z), "round": False}
        found.append(item)
        if len(xy) < ROUND_MIN_POINTS:
            continue
        centre = xy.mean(axis=0)
        for _ in range(2):
            poly, empty = slice_outline(xy, centre)
            if empty or len(poly) < 3:
                break
            _, centre, moments = area_moments(poly)
        if empty or len(poly) < 3:
            continue
        w, v = numpy.linalg.eigh(moments)
        if w[0] <= 0:
            continue
        # The ellipse with these moments has the semi-axes 2 sqrt(w): its
        # radius in the direction u is 1 / sqrt(u' (4 moments)^-1 u).
        d = poly - centre
        r = numpy.hypot(d[:, 0], d[:, 1])
        u = d / numpy.maximum(r, 1e-12)[:, None]
        inverse = numpy.linalg.inv(4 * moments)
        r_ellipse = 1 / numpy.sqrt(numpy.einsum("ij,jk,ik->i", u, inverse, u))
        fit = float(numpy.sqrt(numpy.mean((r / r_ellipse - 1) ** 2)))
        item.update(centre=centre, moments=moments, ratio=float(math.sqrt(w[1] / w[0])), long=v[:, 1],
                    fit=fit, round=fit <= ROUND_FIT)
    return found


def common_axis(slices):
    """The mean long axis of the oval [slices] (by ROUND_MIN), each weighted
    by how oval it is, as a unit 2D vector; and how far the farthest of
    theirs is turned from it, in degrees."""
    import numpy

    oval = [s for s in slices if s["ratio"] >= ROUND_MIN]
    angles = numpy.array([math.atan2(s["long"][1], s["long"][0]) for s in oval])
    weights = numpy.array([s["ratio"] - 1 for s in oval])
    mean = numpy.angle(numpy.sum(weights * numpy.exp(2j * angles))) / 2
    apart = numpy.degrees(numpy.abs((angles - mean + math.pi / 2) % math.pi - math.pi / 2))
    return numpy.array([math.cos(mean), math.sin(mean)]), float(apart.max())


def round_up(obj, s):
    """Rounds [obj] up (see ROUND_SAMPLES) when its kind asks for it and its
    slices agree, and scales it back to size; returns a line saying what it
    did, or None for a kind that isn't rounded up, and how oval its round
    slices were and are at most (long : short), or None."""
    import numpy
    from mathutils import Matrix

    if not s["round_up"]:
        return None, None
    rng = numpy.random.default_rng(3)
    slices = round_slices(surface_samples(obj, ROUND_SAMPLES, rng)[0])
    body = [item for item in slices if item["round"]]
    share = len(body) / ROUND_SLICES
    if share < ROUND_SPAN:
        return (f"  not rounded up: only {share * 100:.0f}% of its height is round or oval in plan (at least "
                f"{ROUND_SPAN * 100:g}% for its main body; a frame or a handle isn't)"), None
    ratios = [item["ratio"] for item in body]
    median = float(numpy.median(ratios))
    if median < ROUND_MIN:
        return f"  not rounded up: round already ({median:.3f} : 1, the median of its round slices)", None
    long, apart = common_axis(body)
    if apart > ROUND_TURN_DEG:
        return (f"  not rounded up: its oval slices are turned {apart:.1f} deg apart (at most {ROUND_TURN_DEG:g} "
                "deg for a squashed round thing)"), None
    short = numpy.array([-long[1], long[0]])
    heights = numpy.array([item["z"] for item in slices])
    measured = numpy.array([math.sqrt((long @ item["moments"] @ long) / (short @ item["moments"] @ short))
                            for item in body])
    factors = numpy.interp(heights, [item["z"] for item in body], measured)
    reach = ROUND_SMOOTH // 2
    padded = numpy.r_[[factors[0]] * reach, factors, [factors[-1]] * reach]
    factors = numpy.array([numpy.median(padded[i:i + ROUND_SMOOTH]) for i in range(len(factors))])
    centre = numpy.median([item["centre"] for item in body], axis=0)
    co = points(obj)
    stretch = numpy.interp(co[:, 2], heights, factors)
    across = (co[:, :2] - centre) @ short
    co[:, :2] += ((stretch - 1) * across)[:, None] * short[None, :]
    obj.data.vertices.foreach_set("co", co.ravel())
    obj.data.update()
    normalise(obj, Matrix.Identity(3), s)
    after = [item for item in round_slices(surface_samples(obj, ROUND_SAMPLES, rng)[0]) if item["round"]]
    now = [item["ratio"] for item in after] or [float("nan")]
    turn = (math.degrees(math.atan2(long[1], long[0])) + 90) % 180 - 90
    return (f"  rounded up: its round slices ({share * 100:.0f}% of its height) were {median:.3f} : 1 (median; "
            f"{min(ratios):.3f} to {max(ratios):.3f}), their long axes {turn:+.1f} deg from x and {apart:.1f} deg "
            f"apart at most; stretched {factors.min():.3f} to {factors.max():.3f} along the short axis; now "
            f"{numpy.median(now):.3f} : 1 (median; at most {max(now):.3f})"), [round(max(ratios), 3),
                                                                            round(max(now), 3)]


def triangulate(obj):
    import bmesh

    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    bmesh.ops.triangulate(mesh, faces=mesh.faces[:])
    mesh.to_mesh(obj.data)
    mesh.free()


def copy_object(bpy, obj, name):
    new = obj.copy()
    new.data = obj.data.copy()
    new.name = new.data.name = name
    new.modifiers.clear()
    bpy.context.scene.collection.objects.link(new)
    return new


def apply_modifier(bpy, obj, modifier):
    """Applies [modifier], the only one on [obj], without operators."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
    old, name = obj.data, obj.data.name
    obj.modifiers.remove(modifier)
    obj.data = mesh
    bpy.data.meshes.remove(old)
    mesh.name = name


def offset(obj, distance):
    """Moves each vertex of [obj] [distance] metres along its normal (out
    when [distance] is positive)."""
    import numpy

    mesh = obj.data
    normals = numpy.zeros(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("normal", normals)
    mesh.vertices.foreach_set("co", (points(obj) + distance * normals.reshape(-1, 3)).ravel())
    mesh.update()


def remeshed(bpy, obj, voxels, name, thicken=THICKEN):
    """A copy of [obj] remeshed into a closed shell, [voxels] across its
    longest side; grown by [thicken] voxels before the remesh and shrunk
    back by as much after it, so its thin sheets stay whole."""
    voxel = max(extent(obj)) / voxels
    shell = copy_object(bpy, obj, name)
    offset(shell, thicken * voxel)
    modifier = shell.modifiers.new("remesh", "REMESH")
    modifier.mode = "VOXEL"
    modifier.voxel_size = voxel
    modifier.adaptivity = 0.0
    modifier.use_smooth_shade = True
    apply_modifier(bpy, shell, modifier)
    offset(shell, -thicken * voxel)
    return shell


def mesh_pieces(mesh):
    """The connected pieces of the bmesh [mesh]: [(area, faces)]."""
    mesh.faces.ensure_lookup_table()
    seen, pieces = set(), []
    for face in mesh.faces:
        if face.index in seen:
            continue
        seen.add(face.index)
        stack, piece, area = [face], [], 0.0
        while stack:
            current = stack.pop()
            piece.append(current)
            area += current.calc_area()
            for edge in current.edges:
                for other in edge.link_faces:
                    if other.index not in seen:
                        seen.add(other.index)
                        stack.append(other)
        pieces.append((area, piece))
    return pieces


def drop_fragments(obj):
    """Deletes the pieces of [obj] with less than FRAGMENT of its main
    piece's area; returns how many it kept, how many it dropped and their
    share of the area."""
    import bmesh

    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    pieces = mesh_pieces(mesh)
    total = sum(area for area, _ in pieces) or 1.0
    main = max(area for area, _ in pieces) if pieces else 0.0
    small = [(area, piece) for area, piece in pieces if area < FRAGMENT * main]
    doomed = [face for _, piece in small for face in piece]
    if doomed:
        bmesh.ops.delete(mesh, geom=doomed, context="FACES")
        mesh.to_mesh(obj.data)
    mesh.free()
    return len(pieces) - len(small), len(small), sum(area for area, _ in small) / total


def joined(a, b, count):
    """For [count] vertices joined pairwise, [a][i] to [b][i] (arrays), the
    lowest-numbered vertex each reaches, by hooking and pointer jumping."""
    import numpy

    root = numpy.arange(count)
    while True:
        ra, rb = root[a], root[b]
        apart = ra != rb
        if not apart.any():
            break
        numpy.minimum.at(root, numpy.maximum(ra, rb)[apart], numpy.minimum(ra, rb)[apart])
        while True:
            jumped = root[root]
            if numpy.array_equal(jumped, root):
                break
            root = jumped
    return root


def piece_areas(obj):
    """The area of each connected piece of [obj]'s mesh, as an array, and
    the piece each of its faces is in, as an array of their indices: as
    mesh_pieces() finds them (save that faces meeting at a vertex only are
    one piece here, which made no difference on the test set's remeshes),
    but in numpy, as a remesh
    FOLIAGE_VOXELS across has millions of faces (the test set's oak at 512
    voxels, 3.9 million: 2 s and 0.5 GB more, against 10 s and 3.4 GB
    through a bmesh). Its vertices are joined along its edges, each to the
    lowest-numbered one it reaches, by hooking and pointer jumping."""
    import numpy

    mesh = obj.data
    edges = numpy.zeros(len(mesh.edges) * 2, dtype=numpy.int64)
    mesh.edges.foreach_get("vertices", edges)
    root = joined(edges[0::2], edges[1::2], len(mesh.vertices))
    starts = numpy.zeros(len(mesh.polygons), dtype=numpy.int64)
    mesh.polygons.foreach_get("loop_start", starts)
    corners = numpy.zeros(len(mesh.loops), dtype=numpy.int64)
    mesh.loops.foreach_get("vertex_index", corners)
    areas = numpy.zeros(len(mesh.polygons))
    mesh.polygons.foreach_get("area", areas)
    _, piece = numpy.unique(root[corners[starts]], return_inverse=True)
    return numpy.bincount(piece, weights=areas), piece


def plain_fragments(bpy, obj, voxels, name):
    """The share of [obj]'s area that breaks off into fragments (see
    FRAGMENT) when it is remeshed as it is (not grown first; see FOLIAGE),
    [voxels] across."""
    plain = remeshed(bpy, obj, voxels, name, thicken=0.0)
    areas, _ = piece_areas(plain)
    bpy.data.objects.remove(plain, do_unlink=True)
    if not len(areas) or not areas.sum():
        return 0.0
    return float(areas[areas < FRAGMENT * areas.max()].sum() / areas.sum())


def shadow_plates(shell):
    """The pieces of [shell] that are cast shadows (see SHADOW_LAYER):
    (their indices, their shares of the area, and the vertices of every
    piece, an n x 3 array each)."""
    import bmesh
    import numpy

    mesh = bmesh.new()
    mesh.from_mesh(shell.data)
    pieces = mesh_pieces(mesh)
    co = [numpy.array([v.co[:] for v in {v for face in faces for v in face.verts}]) for _, faces in pieces]
    mesh.free()
    if not pieces:
        return [], [], co
    areas = numpy.array([area for area, _ in pieces])
    main = int(areas.argmax())
    low = min(c[:, 2].min() for c in co)
    layer = SHADOW_LAYER * (max(c[:, 2].max() for c in co) - low)
    standing = [(c, c[:, 2].min()) for c in co if c[:, 2].max() - low > layer]
    plates = []
    for i, c in enumerate(co):
        span = c.max(axis=0) - c.min(axis=0)
        wide = max(span[0], span[1])
        if (i == main or areas[i] < FRAGMENT * areas[main] or c[:, 2].max() - low > layer
                or wide < SHADOW_BROAD * span[2]):
            continue
        corner, cell, top = c[:, :2].min(axis=0), wide / SHADOW_CELLS, c[:, 2].max()

        def cells(xy):
            return {tuple(k) for k in numpy.floor((xy - corner) / cell).astype(int)}

        footprint, reached = cells(c[:, :2]), set()
        for other, bottom in standing:
            if bottom < top:
                continue
            near = other[(other[:, 2] <= top + layer) & numpy.all(other[:, :2] >= corner, axis=1)
                         & numpy.all(other[:, :2] <= corner + span[:2], axis=1)]
            reached |= cells(near[:, :2])
        if len(footprint & reached) < SHADOW_CARRY * len(footprint):
            plates.append(i)
    return plates, [float(areas[i] / areas.sum()) for i in plates], co


def shadow_vertices(raw, plates, co):
    """The indices of the vertices of [raw] that make the cast shadows
    [plates] (pieces of the shell, whose vertices are [co]; see
    shadow_plates()): every connected part of [raw] at least half of whose
    vertices are nearer to a plate than to any other piece of the shell. A
    whole part goes, so does the edge of a plate that the shell joined to
    the model where it touched it."""
    import bmesh
    import numpy
    from mathutils.kdtree import KDTree

    margin = 4 * max(extent(raw)) / REMESH_VOXELS
    low = numpy.min([co[i].min(axis=0) for i in plates], axis=0) - margin
    high = numpy.max([co[i].max(axis=0) for i in plates], axis=0) + margin
    p = points(raw)
    candidates = numpy.nonzero(numpy.all((p >= low) & (p <= high), axis=1))[0]
    near = [(i, c[numpy.all((c >= low - 2 * margin) & (c <= high + 2 * margin), axis=1)])
            for i, c in enumerate(co)]
    tree = KDTree(sum(len(c) for _, c in near))
    labels = []
    for i, c in near:
        for point in c:
            tree.insert(point, len(labels))
            labels.append(i)
    tree.balance()
    on_plates = set(plates)
    shadow = {int(k) for k in candidates if labels[tree.find(p[k])[1]] in on_plates}
    mesh = bmesh.new()
    mesh.from_mesh(raw.data)
    mesh.verts.ensure_lookup_table()
    seen, doomed = set(), []
    for first in shadow:
        if first in seen:
            continue
        seen.add(first)
        stack, part = [first], []
        while stack:
            current = stack.pop()
            part.append(current)
            for edge in mesh.verts[current].link_edges:
                other = edge.other_vert(mesh.verts[current]).index
                if other not in seen:
                    seen.add(other)
                    stack.append(other)
        if 2 * sum(1 for k in part if k in shadow) >= len(part):
            doomed += part
    mesh.free()
    return doomed


def delete_vertices(obj, indices, faces=()):
    """Deletes the vertices [indices] of [obj] and their faces, and the
    faces [faces] (indices too), with what they leave loose."""
    import bmesh

    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    mesh.verts.ensure_lookup_table()
    mesh.faces.ensure_lookup_table()
    verts = [mesh.verts[i] for i in indices]
    if faces:
        bmesh.ops.delete(mesh, geom=[mesh.faces[i] for i in faces], context="FACES")
    bmesh.ops.delete(mesh, geom=[v for v in verts if v.is_valid], context="VERTS")
    mesh.to_mesh(obj.data)
    mesh.free()
    obj.data.update()


def albedo_corners(obj):
    """The base colour of [obj] at each corner of its faces (the nearest
    pixel of its material's texture, else the material's colour), an n x 3
    array, and each corner's share of its face's area; (None, None) when
    it has no UVs."""
    import numpy

    mesh = obj.data
    if not mesh.uv_layers:
        return None, None
    count = len(mesh.loops)
    uv = numpy.zeros(count * 2)
    mesh.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    totals = numpy.zeros(len(mesh.polygons), dtype=numpy.int64)
    mesh.polygons.foreach_get("loop_total", totals)
    materials = numpy.zeros(len(mesh.polygons), dtype=numpy.int64)
    mesh.polygons.foreach_get("material_index", materials)
    areas = numpy.zeros(len(mesh.polygons))
    mesh.polygons.foreach_get("area", areas)
    material = numpy.repeat(materials, totals)
    rgb = numpy.full((count, 3), 0.8)
    for i, slot in enumerate(mesh.materials):
        shader = principled(slot)
        socket = shader.inputs["Base Color"] if shader is not None else None
        texture, channel = linked_image(socket) if socket is not None else (None, None)
        here = material == i
        if texture is None or channel is not None or texture.image is None or not all(texture.image.size):
            if socket is not None:
                rgb[here] = tuple(socket.default_value)[:3]
            continue
        width, height = texture.image.size
        pixels = numpy.zeros(width * height * 4, dtype=numpy.float32)
        texture.image.pixels.foreach_get(pixels)
        pixels = pixels.reshape(height, width, 4)
        u = numpy.clip(((uv[here, 0] % 1.0) * width).astype(numpy.int64), 0, width - 1)
        v = numpy.clip(((uv[here, 1] % 1.0) * height).astype(numpy.int64), 0, height - 1)
        rgb[here] = pixels[v, u, :3]
    return rgb, numpy.repeat(areas / numpy.maximum(totals, 1), totals)


def luminance(rgb):
    import numpy

    return rgb @ numpy.array([0.2126, 0.7152, 0.0722])


def saturation(rgb):
    import numpy

    high, low = rgb.max(axis=1), rgb.min(axis=1)
    return numpy.where(high > 1e-6, (high - low) / numpy.maximum(high, 1e-6), 0.0)


def weighted_median(values, weights):
    import numpy

    order = numpy.argsort(values)
    total = numpy.cumsum(weights[order])
    return float(values[order][min(numpy.searchsorted(total, total[-1] / 2), len(order) - 1)])


def shadow_skirts(bpy, raw, shell):
    """The cast shadows fused into the model's own raw part as a thin
    skirt at its foot (see SKIRT_THICK): (the indices of the faces of [raw]
    that make them, how many there are, their share of [raw]'s area).
    [shell] is [raw] remeshed REMESH_VOXELS across."""
    import numpy
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree

    rgb, corner_area = albedo_corners(raw)
    sc = points(shell)
    if rgb is None or not len(sc) or not corner_area.sum():
        return [], 0, 0.0
    voxel = max(extent(raw)) / REMESH_VOXELS
    low = sc[:, 2].min()
    layer = SHADOW_LAYER * (sc[:, 2].max() - low)
    piece_area, face_piece = piece_areas(shell)
    main = int(piece_area.argmax())
    tree = BVHTree.FromObject(shell, bpy.context.evaluated_depsgraph_get())
    foot = sc[sc[:, 2] - low <= layer, :2]
    corner = foot.min(axis=0) - voxel
    nx, ny = (numpy.ceil((foot.max(axis=0) + voxel - corner) / voxel).astype(int) + 1)
    # The sheet's bottom and top in each skirt column, NaN elsewhere.
    bottom, top = numpy.full((nx, ny), numpy.nan), numpy.full((nx, ny), numpy.nan)
    up, start = Vector((0.0, 0.0, 1.0)), low - voxel
    for i in range(nx):
        for j in range(ny):
            x, y = corner[0] + (i + 0.5) * voxel, corner[1] + (j + 0.5) * voxel
            hits, z = [], start
            while len(hits) < 3:
                location, _normal, face, _distance = tree.ray_cast(Vector((x, y, z)), up)
                if location is None:
                    break
                hits.append((location.z, face))
                z = location.z + 1e-4 * voxel
            if (len(hits) < 2 or hits[1][0] - low > layer or face_piece[hits[0][1]] != main
                    or hits[1][0] - hits[0][0] > SKIRT_THICK * voxel
                    or (len(hits) > 2 and hits[2][0] - hits[1][0] < SKIRT_CLEAR * voxel)):
                continue
            bottom[i, j], top[i, j] = hits[0][0], hits[1][0]
    # The colour of each sheet: the raw model's, on the face nearest to
    # the sheet's top (the mean of its corners).
    mesh = raw.data
    corners = numpy.zeros(len(mesh.loops), dtype=numpy.int64)
    mesh.loops.foreach_get("vertex_index", corners)
    starts = numpy.zeros(len(mesh.polygons), dtype=numpy.int64)
    mesh.polygons.foreach_get("loop_start", starts)
    totals = numpy.zeros(len(mesh.polygons), dtype=numpy.int64)
    mesh.polygons.foreach_get("loop_total", totals)
    face_rgb = numpy.add.reduceat(rgb, starts, axis=0) / totals[:, None]
    surface = BVHTree.FromObject(raw, bpy.context.evaluated_depsgraph_get())
    colour = numpy.ones((nx, ny, 3))
    for i, j in zip(*numpy.nonzero(numpy.isfinite(top))):
        _location, _normal, face, _distance = surface.find_nearest(
            Vector((corner[0] + (i + 0.5) * voxel, corner[1] + (j + 0.5) * voxel, top[i, j])))
        if face is not None:
            colour[i, j] = face_rgb[face]
    colour = colour.reshape(-1, 3)
    dark = SKIRT_DARK * weighted_median(luminance(rgb), corner_area)
    shadowed = ((luminance(colour) < dark) & (saturation(colour) < SKIRT_GREY)
                & (colour[:, 2] >= colour[:, 0])).reshape(nx, ny)
    keep = numpy.zeros((nx, ny), dtype=bool)
    seen, skirts = set(), 0
    for first in zip(*numpy.nonzero(shadowed)):
        if first in seen:
            continue
        seen.add(first)
        stack, patch = [first], []
        while stack:
            i, j = stack.pop()
            patch.append((i, j))
            for di in (-1, 0, 1):
                for dj in (-1, 0, 1):
                    other = (i + di, j + dj)
                    if (0 <= other[0] < nx and 0 <= other[1] < ny and other not in seen
                            and shadowed[other]):
                        seen.add(other)
                        stack.append(other)
        if len(patch) >= SKIRT_MIN:
            skirts += 1
            for cell in patch:
                keep[cell] = True
    if not skirts:
        return [], 0, 0.0
    # The raw model's faces whose every corner is in the skirts' columns or
    # next to them (their edge falls in the columns beyond), from a voxel
    # under their sheet to a voxel over it: a face that reaches further
    # (into a plinth the shadow runs into) stays.
    under, over = numpy.full((nx + 2, ny + 2), numpy.inf), numpy.full((nx + 2, ny + 2), -numpy.inf)
    for di in (0, 1, 2):
        for dj in (0, 1, 2):
            window = (slice(di, di + nx), slice(dj, dj + ny))
            under[window] = numpy.where(keep, numpy.minimum(under[window], bottom), under[window])
            over[window] = numpy.where(keep, numpy.maximum(over[window], top), over[window])
    p = points(raw)
    cell = numpy.floor((p[:, :2] - corner) / voxel).astype(numpy.int64) + 1
    inside = numpy.all((cell >= 0) & (cell < (nx + 2, ny + 2)), axis=1)
    flat = numpy.where(inside, cell[:, 0] * (ny + 2) + cell[:, 1], 0)
    doomed = numpy.nonzero(inside & (p[:, 2] >= under.ravel()[flat] - voxel)
                           & (p[:, 2] <= over.ravel()[flat] + voxel))[0]
    gone = numpy.zeros(len(p), dtype=bool)
    gone[doomed] = True
    face_gone = numpy.logical_and.reduceat(gone[corners], starts)
    # And what that leaves loose of them: each part of the rest (its faces
    # joined at their corners) that a deleted face touches and that lies
    # wholly under the skirts' highest sheet, give or take a voxel, as the
    # far edge of a sheet whose last column fell short of the skirt can.
    face_of = numpy.repeat(numpy.arange(len(starts)), totals)
    rest = ~face_gone[face_of]
    root = joined(corners[rest], corners[starts[face_of[rest]]], len(p))
    part = root[corners[starts]]
    touched = numpy.zeros(len(p), dtype=bool)
    touched[corners[~rest]] = True
    high = numpy.zeros(len(p), dtype=bool)
    high[part[~face_gone & numpy.logical_or.reduceat(p[corners, 2] > numpy.nanmax(top[keep]) + voxel, starts)]] = True
    near = numpy.zeros(len(p), dtype=bool)
    near[part[~face_gone & numpy.logical_or.reduceat(touched[corners], starts)]] = True
    face_gone |= ~face_gone & near[part] & ~high[part]
    areas = numpy.zeros(len(mesh.polygons))
    mesh.polygons.foreach_get("area", areas)
    return ([int(k) for k in numpy.nonzero(face_gone)[0]], skirts,
            float(areas[face_gone].sum() / max(areas.sum(), 1e-12)))


def decimated(bpy, source, target, name):
    """A copy of [source] collapsed to about [target] triangles."""
    obj = copy_object(bpy, source, name)
    count = triangles(obj)
    for _ in range(4):
        if count <= target:
            break
        modifier = obj.modifiers.new("decimate", "DECIMATE")
        modifier.decimate_type = "COLLAPSE"
        modifier.use_collapse_triangulate = True
        modifier.ratio = max(target / count * 0.995, 1e-6)
        apply_modifier(bpy, obj, modifier)
        triangulate(obj)
        new_count = triangles(obj)
        if new_count >= count:
            break
        count = new_count
    return obj


class Surface:
    """A mesh to measure others against: points on it, picked by area, and
    a BVH to find the nearest point on it."""

    def __init__(self, bpy, obj, rng):
        from mathutils.bvhtree import BVHTree

        self.rng = rng
        self.points = surface_points(obj, ERROR_SAMPLES, rng)
        self.tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())

    def error(self, bpy, obj):
        """The distance between [obj] and this surface (see
        ERROR_PERCENTILE), in metres."""
        import numpy
        from mathutils.bvhtree import BVHTree

        tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
        there = [nearest_distance(tree, p) for p in self.points]
        back = [nearest_distance(self.tree, p) for p in surface_points(obj, ERROR_SAMPLES, self.rng)]
        return float(numpy.percentile(numpy.array(there + back), ERROR_PERCENTILE))


def nearest_distance(tree, point):
    found = tree.find_nearest(point)
    return found[3] if found[0] is not None else float("inf")


def surface_points(obj, count, rng):
    """[count] points on [obj]'s surface, picked by area, as a list."""
    return surface_samples(obj, count, rng)[0].tolist()


def surface_samples(obj, count, rng):
    """[count] points on [obj]'s surface, picked by area, and the normals
    of the triangles they are on: two (count, 3) arrays."""
    import numpy

    mesh = obj.data
    mesh.calc_loop_triangles()
    tris = numpy.zeros(len(mesh.loop_triangles) * 3, dtype=numpy.int64)
    mesh.loop_triangles.foreach_get("vertices", tris)
    tris = tris.reshape(-1, 3)
    co = points(obj)
    a, b, c = co[tris[:, 0]], co[tris[:, 1]], co[tris[:, 2]]
    cross = numpy.cross(b - a, c - a)
    areas = numpy.linalg.norm(cross, axis=1)
    picked = rng.choice(len(tris), count, p=areas / areas.sum())
    r1, r2 = numpy.sqrt(rng.random(count)), rng.random(count)
    a, b, c = a[picked], b[picked], c[picked]
    normals = cross[picked] / areas[picked, None]
    return (1 - r1)[:, None] * a + (r1 * (1 - r2))[:, None] * b + (r1 * r2)[:, None] * c, normals


def search(bpy, base, surface, s, name):
    """The fewest triangles (from MIN_TRIANGLES to the ceiling) [base]
    simplifies to within the tolerance of [surface]; at the ceiling when
    none is. Returns (LOD0, its error in metres), or (None, None) when
    [base] can't be simplified to its ceiling."""
    tolerance = s["tolerance"] * s["size_m"]

    def attempt(target):
        obj = decimated(bpy, base, target, f"{name}_try")
        return obj, surface.error(bpy, obj)

    best, best_error = attempt(s["ceiling"])
    if triangles(best) > s["ceiling"]:
        bpy.data.objects.remove(best, do_unlink=True)
        return None, None
    if best_error > tolerance:
        return best, best_error
    low, high = MIN_TRIANGLES, triangles(best)
    while high > low * SEARCH_PRECISION:
        target = max(MIN_TRIANGLES, int(math.sqrt(low * high)))
        if target >= high:
            break
        obj, error = attempt(target)
        if error <= tolerance and triangles(obj) < triangles(best):
            bpy.data.objects.remove(best, do_unlink=True)
            best, best_error, high = obj, error, triangles(obj)
        else:
            bpy.data.objects.remove(obj, do_unlink=True)
            if target <= low:
                break
            low = target
    return best, best_error


def lod_targets(s, lod0_triangles):
    return [max(MIN_TRIANGLES, round(lod0_triangles * ratio)) for ratio in s["lod_ratios"][1:]]


def simplified_lod(bpy, source, ceiling, target, surface, tolerance, name):
    """[source] simplified to [target] triangles, or to the fewest above it
    (and under [ceiling]) that stay within [tolerance] (metres) of
    [surface]; None when none under [ceiling] does."""
    best = decimated(bpy, source, target, name)
    if triangles(best) < ceiling and surface.error(bpy, best) <= tolerance:
        return best
    bpy.data.objects.remove(best, do_unlink=True)
    best = None
    low, high = target, ceiling
    while high > low * SEARCH_PRECISION:
        attempt = int(math.sqrt(low * high))
        obj = decimated(bpy, source, attempt, name)
        if triangles(obj) < high and surface.error(bpy, obj) <= tolerance:
            if best is not None:
                bpy.data.objects.remove(best, do_unlink=True)
            best, high = obj, triangles(obj)
        else:
            bpy.data.objects.remove(obj, do_unlink=True)
            if attempt <= low:
                break
            low = attempt
    return best


def make_lod(bpy, raw, lod0, voxels0, previous, previous_voxels, target, surface, tolerance, bases, name):
    """The LOD [name]: [lod0] simplified to [target] triangles, within
    [tolerance] of [surface] (see simplified_lod()). When that stops short
    (over LOD_SLACK x [target]), it is made from the coarser shells of
    LOD_SHELL_VOXELS (those coarser than [voxels0], LOD0's) instead, when
    one gets closer to [target], with LOD0's UVs carried over (see
    carry_uvs()); when nothing gets under [previous], the LOD before (from
    the shell of [previous_voxels]), it is a copy of that. Returns (the
    LOD, the voxels of the shell it came from, or None when it came from
    LOD0). [bases] keeps the coarser shells, simplified, for the next LOD;
    the caller deletes them."""
    best = simplified_lod(bpy, lod0, triangles(previous), target, surface, tolerance, name)
    voxels = None
    for shell_voxels in [v for v in LOD_SHELL_VOXELS if v < voxels0]:
        if best is not None and triangles(best) <= LOD_SLACK * target:
            break
        if shell_voxels not in bases:
            shell = remeshed(bpy, raw, shell_voxels, f"{raw.name}_shell{shell_voxels}")
            drop_fragments(shell)
            triangulate(shell)
            bases[shell_voxels] = decimated(bpy, shell, max(SEARCH_BASE, 4 * triangles(lod0)),
                                            f"{raw.name}_base{shell_voxels}")
            bpy.data.objects.remove(shell, do_unlink=True)
        ceiling = triangles(best) if best is not None else triangles(previous)
        lod = simplified_lod(bpy, bases[shell_voxels], ceiling, target, surface, tolerance, name)
        if lod is not None:
            if best is not None:
                bpy.data.objects.remove(best, do_unlink=True)
            best, voxels = lod, shell_voxels
    if best is None:
        best, voxels = copy_object(bpy, previous, name), previous_voxels
    elif voxels is not None:
        carry_uvs(lod0, best, tolerance)
        set_materials(best, list(lod0.data.materials))
    best.name = best.data.name = name
    return best, voxels


def uv_islands(mesh):
    """The UV island of each face of the bmesh [mesh] (faces that share an
    edge and its UVs are on one island), as a list of island numbers."""
    uv = mesh.loops.layers.uv.active
    parent = list(range(len(mesh.faces)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    def uv_at(face, vert):
        return next(loop[uv].uv for loop in face.loops if loop.vert is vert)

    for edge in mesh.edges:
        if len(edge.link_faces) != 2:
            continue
        a, b = edge.link_faces
        if all((uv_at(a, v) - uv_at(b, v)).length < 1e-6 for v in edge.verts):
            parent[root(a.index)] = root(b.index)
    return [root(i) for i in range(len(mesh.faces))]


def carry_uvs(lod0, lod, reach):
    """Gives [lod] (made from another shell than [lod0]) LOD0's UVs, so it
    shares its texture and condition mask: each face of [lod] is put on the
    UV island of the face of LOD0 nearest its centre (facing the same way,
    within [reach] metres, else the nearest), and each of its corners takes
    the UV of the nearest point on that island. A face that spans islands
    on LOD0 is squeezed onto one, which shows only from as far as a LOD is
    seen; the bake fills the gaps between the islands (see Baker)."""
    import bmesh
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    from mathutils.geometry import barycentric_transform

    source = bmesh.new()
    source.from_mesh(lod0.data)
    source.faces.ensure_lookup_table()
    source.verts.ensure_lookup_table()
    uv = source.loops.layers.uv.active
    island = uv_islands(source)
    co = [v.co.copy() for v in source.verts]
    faces = [[v.index for v in f.verts] for f in source.faces]
    uvs = [[Vector((loop[uv].uv.x, loop[uv].uv.y, 0.0)) for loop in f.loops] for f in source.faces]
    whole = BVHTree.FromPolygons(co, faces)
    members = {}
    for i, number in enumerate(island):
        members.setdefault(number, []).append(i)
    trees = {number: (BVHTree.FromPolygons(co, [faces[i] for i in found]), found)
             for number, found in members.items()}
    source.free()

    def uv_on(number, point):
        tree, found = trees[number]
        hit, _normal, index, _distance = tree.find_nearest(point)
        face = found[index]
        a, b, c = (co[i] for i in faces[face])
        return barycentric_transform(hit, a, b, c, *uvs[face])

    mesh = bmesh.new()
    mesh.from_mesh(lod.data)
    for layer in list(mesh.loops.layers.uv):
        mesh.loops.layers.uv.remove(layer)
    target = mesh.loops.layers.uv.new("UVMap")
    for face in mesh.faces:
        centre, normal = face.calc_center_median(), face.normal
        near = [hit for hit in whole.find_nearest_range(centre, reach) if hit[1].dot(normal) > 0]
        index = min(near, key=lambda hit: hit[3])[2] if near else whole.find_nearest(centre)[2]
        for loop in face.loops:
            found = uv_on(island[index], loop.vert.co)
            loop[target].uv = (found.x, found.y)
    mesh.to_mesh(lod.data)
    mesh.free()


def simplify(bpy, raw, fine, surface, s, name):
    """LOD0, searched for (see search()) on [fine], the shell, and when that
    can't be simplified to the ceiling, on coarser shells (SHELL_VOXELS),
    whose tunnels and slits have closed; the error is always measured
    against [fine]. Returns (LOD0, its error in metres, the voxels of the
    shell it came from), or (None, None, None) when even the coarsest shell
    can't be simplified to the ceiling."""
    for voxels in SHELL_VOXELS:
        shell = fine if voxels == REMESH_VOXELS else remeshed(bpy, raw, voxels, f"{name}_shell{voxels}")
        if shell is not fine:
            drop_fragments(shell)
            triangulate(shell)
        base = decimated(bpy, shell, max(SEARCH_BASE, 4 * s["ceiling"]), f"{name}_base{voxels}")
        lod0, error = search(bpy, base, surface, s, name)
        for obj in {shell, base} - {fine}:
            bpy.data.objects.remove(obj, do_unlink=True)
        if lod0 is not None:
            return lod0, error, voxels
    return None, None, None


def shade(obj, smooth_angle=SHARP_ANGLE):
    """Smooth shading, with the edges sharper than [smooth_angle] (degrees)
    flat."""
    obj.data.shade_smooth()
    if smooth_angle is not None:
        obj.data.set_sharp_from_angle(angle=math.radians(smooth_angle))


def unwrap(bpy, obj):
    while obj.data.uv_layers:
        obj.data.uv_layers.remove(obj.data.uv_layers[0])
    obj.data.uv_layers.new(name="UVMap")
    select_only(bpy, [obj], obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(UV_ANGLE), island_margin=UV_MARGIN)
    bpy.ops.object.mode_set(mode="OBJECT")


def new_material(bpy, name):
    material = bpy.data.materials.new(name)
    if material.node_tree is None or not material.node_tree.nodes:
        material.use_nodes = True
    return material


def emission_material(bpy, name, build):
    """A material that emits what [build](nodes, links) returns (a colour
    or float socket): what an EMIT bake reads."""
    material = new_material(bpy, name)
    nodes, links = material.node_tree.nodes, material.node_tree.links
    for node in list(nodes):
        nodes.remove(node)
    emission = nodes.new("ShaderNodeEmission")
    output = nodes.new("ShaderNodeOutputMaterial")
    links.new(emission.outputs["Emission"], output.inputs["Surface"])
    links.new(build(nodes, links), emission.inputs["Color"])
    return material


def linked_image(socket):
    """The image texture node feeding [socket], directly or through a
    Separate Color node (and which of its channels), or (None, None)."""
    if not socket.is_linked:
        return None, None
    link = socket.links[0]
    node = link.from_node
    if node.type == "TEX_IMAGE":
        return node, None
    if node.type in ("SEPARATE_COLOR", "SEPRGB") and node.inputs[0].is_linked:
        source = node.inputs[0].links[0].from_node
        if source.type == "TEX_IMAGE":
            return source, link.from_socket.name
    return None, None


def principled(material):
    if material is None or material.node_tree is None:
        return None
    return next((node for node in material.node_tree.nodes if node.type == "BSDF_PRINCIPLED"), None)


def source_channel(bpy, material, socket_name, nodes, links):
    """A socket in [nodes] giving what [material]'s Principled BSDF reads
    for [socket_name]: a copy of its texture (and channel), else its
    value."""
    shader = principled(material)
    socket = shader.inputs[socket_name] if shader is not None else None
    texture, channel = linked_image(socket) if socket is not None else (None, None)
    if texture is not None:
        node = nodes.new("ShaderNodeTexImage")
        node.image = texture.image
        node.interpolation = texture.interpolation
        if texture.inputs["Vector"].is_linked:
            uv = texture.inputs["Vector"].links[0].from_node
            if uv.type == "UVMAP":
                coord = nodes.new("ShaderNodeUVMap")
                coord.uv_map = uv.uv_map
                links.new(coord.outputs["UV"], node.inputs["Vector"])
        if channel is None:
            return node.outputs["Color"]
        split = nodes.new("ShaderNodeSeparateColor")
        links.new(node.outputs["Color"], split.inputs["Color"])
        return split.outputs[channel]
    value = nodes.new("ShaderNodeRGB")
    default = socket.default_value if socket is not None else (0.0 if socket_name == "Metallic" else 0.8)
    value.outputs[0].default_value = (tuple(default)[:3] + (1.0,)) if hasattr(default, "__len__") \
        else (default, default, default, 1.0)
    return value.outputs[0]


def mapped(nodes, links, socket, low, high):
    """[socket] mapped from [low, high] to 0..1, clamped."""
    node = nodes.new("ShaderNodeMapRange")
    node.clamp = True
    node.inputs["From Min"].default_value = low
    node.inputs["From Max"].default_value = high
    links.new(socket, node.inputs["Value"])
    return node.outputs["Result"]


def set_materials(obj, materials):
    """Gives [obj] [materials], one per slot it had. The slots are
    replaced in place: clearing them would put every face on the first."""
    slots = obj.data.materials
    if len(slots) == len(materials):
        for i, material in enumerate(materials):
            slots[i] = material
        return
    slots.clear()
    for material in materials:
        slots.append(material)


class Baker:
    """Bakes onto LOD0's UVs: each bake() writes one image from one source
    object, the target's material reading it through its active image
    node."""

    def __init__(self, bpy, target, s, tolerance):
        self.bpy = bpy
        self.target = target
        self.size = s["texture_size"]
        scene = bpy.context.scene
        scene.render.engine = "CYCLES"
        scene.cycles.device = "CPU"
        scene.cycles.samples = BAKE_SAMPLES
        # Every bake fills the whole texture, not just a margin round LOD0's
        # UV islands: each texel it doesn't reach (between the islands, or
        # where its rays missed the source) takes the value at the nearest
        # edge of what it did (Blender's EXTEND margin, as wide as the
        # texture). LOD1 and LOD2 share LOD0's UVs, and some of their faces
        # span the gaps between its islands: where the collapse merged
        # vertices across a seam, or where a face carried over onto one
        # island (see carry_uvs()) covers a dent in it. With an 8 px margin
        # those gaps stayed black, and such faces showed as dark slits, the
        # geometry under them whole (#146: in the front and three-quarter
        # views, 1.7% of the test set's ghost coat's LOD2, 3.8% of its
        # battle axe's). Every texel the bake reaches is the same either way.
        scene.render.bake.margin = self.size
        scene.render.bake.margin_type = "EXTEND"
        self.cage = max(CAGE * s["size_m"], RAY_TOLERANCES * tolerance / 2)
        self.ray = max(RAY * s["size_m"], RAY_TOLERANCES * tolerance)
        self.material = new_material(bpy, f"{target.name}_material")
        self.node = self.material.node_tree.nodes.new("ShaderNodeTexImage")
        self.material.node_tree.nodes.active = self.node
        set_materials(target, [self.material])

    def bake(self, source, name, kind="EMIT", data=True):
        image = self.bpy.data.images.new(name, self.size, self.size, alpha=False)
        if data:
            image.colorspace_settings.name = "Non-Color"
        self.node.image = image
        select_only(self.bpy, [source, self.target], self.target)
        options = {"normal_space": "TANGENT"} if kind == "NORMAL" else {}
        self.bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=self.cage,
                                 max_ray_distance=self.ray, margin=self.size, **options)
        return image


def finish_material(material, albedo, normal):
    """LOD0's material as it is exported: the albedo as the base colour, the
    normal map, matte."""
    material.use_backface_culling = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    for node in list(nodes):
        nodes.remove(node)
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    output = nodes.new("ShaderNodeOutputMaterial")
    links.new(shader.outputs["BSDF"], output.inputs["Surface"])
    shader.inputs["Roughness"].default_value = 1.0
    shader.inputs["Metallic"].default_value = 0.0
    colour = nodes.new("ShaderNodeTexImage")
    colour.image = albedo
    links.new(colour.outputs["Color"], shader.inputs["Base Color"])
    bumps = nodes.new("ShaderNodeTexImage")
    bumps.image = normal
    normal_map = nodes.new("ShaderNodeNormalMap")
    links.new(bumps.outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])


def save_image(image, path):
    image.filepath_raw = path
    image.file_format = "PNG"
    image.save()


def condition_mask(bpy, cavity, edges, metal, name):
    """One image of the three bakes' first channels: R, G and B."""
    import numpy

    size = cavity.size[0]
    channels = []
    for image in (cavity, edges, metal):
        pixels = numpy.zeros(size * size * 4, dtype=numpy.float32)
        image.pixels.foreach_get(pixels)
        channels.append(pixels.reshape(-1, 4)[:, 0])
    mask = bpy.data.images.new(name, size, size, alpha=False)
    mask.colorspace_settings.name = "Non-Color"
    rgba = numpy.stack(channels + [numpy.ones_like(channels[0])], axis=1)
    mask.pixels.foreach_set(numpy.clip(rgba, 0.0, 1.0).ravel())
    return mask


def clean(bpy, job):
    """Cleans the raw model up and writes the asset; returns the result."""
    import numpy

    s, name = job["settings"], job["name"]
    bpy.ops.wm.read_homefile(use_empty=True)
    source = import_raw(bpy, job["raw"])
    raw_triangles = triangles(source)
    plated, fused, shadow_share = 0, 0, 0.0
    for search in range(SHADOW_SEARCHES + 1):
        raw = copy_object(bpy, source, f"{name}_raw")
        rotation, how, walls = orient(bpy, raw, s)
        normalise(raw, rotation, s)
        if search == SHADOW_SEARCHES:
            break
        found = remeshed(bpy, raw, REMESH_VOXELS, f"{name}_shadows")
        plates, shares, plate_points = shadow_plates(found)
        doomed = shadow_vertices(raw, plates, plate_points) if plates else []
        skirt, skirts, skirt_share = shadow_skirts(bpy, raw, found)
        bpy.data.objects.remove(found, do_unlink=True)
        if not plates and not skirt:
            break
        delete_vertices(source, doomed, skirt)
        # A later look at a skirt finds what the first left of it (the
        # faces that reached out of its columns), not another.
        plated, fused = plated + len(plates), max(fused, skirts)
        shadow_share += sum(shares) + skirt_share
        bpy.data.objects.remove(raw, do_unlink=True)
    bpy.data.objects.remove(source, do_unlink=True)
    shadows = plated + fused
    if shadows:
        how += (f"; dropped {shadows} cast shadow{'s' if shadows != 1 else ''} at its base "
                + (f"({fused} fused to it) " if fused else "")
                + f"({shadow_share * 100:.2f}% of the area) and turned it again without them")
    squared, lean = square_up(raw, s, walls)
    rounded, oval = round_up(raw, s)
    size = extent(raw)
    lines = [f"{name}: raw {raw_triangles} triangles -> {job['glb']}", f"  {how}"] + [
        line for line in (squared, rounded) if line] + [
        f"  size {size[0]:.3f} x {size[1]:.3f} x {size[2]:.3f} m (x, y, z; z up), origin at the {s['origin']}"]

    broken = plain_fragments(bpy, raw, REMESH_VOXELS, f"{name}_plain")
    if broken >= FOLIAGE:
        still = plain_fragments(bpy, raw, FOLIAGE_VOXELS, f"{name}_fine")
        if still >= FOLIAGE_FINE:
            return {"status": "foliage", "lines": lines,
                    "reason": f"{broken * 100:.1f}% of its surface breaks off into fragments when it is remeshed, "
                              f"and {still * 100:.1f}% still does at {FOLIAGE_VOXELS} voxels (thin leaves, needles "
                              f"or twigs; at most {FOLIAGE * 100:g}% for a solid model, and {FOLIAGE_FINE * 100:g}% "
                              f"at {FOLIAGE_VOXELS} voxels for one of thin sheets)"}
        lines.append(f"  thin sheets, not foliage: {broken * 100:.1f}% of its surface breaks off into fragments "
                     f"when it is remeshed as it is, but {still * 100:.2f}% at {FOLIAGE_VOXELS} voxels")
    shell = remeshed(bpy, raw, REMESH_VOXELS, f"{name}_shell")
    kept, dropped, dropped_share = drop_fragments(shell)
    triangulate(shell)
    lines.append(f"  shell: {triangles(shell)} triangles in {kept} piece{'s' if kept != 1 else ''}"
                 + (f"; dropped {dropped} fragment{'s' if dropped != 1 else ''} "
                    f"({dropped_share * 100:.2f}% of the area)" if dropped else ""))
    surface = Surface(bpy, shell, numpy.random.default_rng(1))
    lod0, error, voxels = simplify(bpy, raw, shell, surface, s, name)
    if lod0 is None:
        return {"status": "foliage", "lines": lines,
                "reason": f"it can't be simplified to its ceiling of {s['ceiling']} triangles, even from a shell "
                          f"of {SHELL_VOXELS[-1]} voxels"}
    lod0.name = lod0.data.name = f"{name}_LOD0"
    tolerance = s["tolerance"] * s["size_m"]
    within = "within" if error <= tolerance else "over"
    lines.append(f"  LOD0: {triangles(lod0)} triangles (ceiling {s['ceiling']}; from the {voxels}-voxel shell), "
                 f"{error / s['size_m'] * 100:.2f}% of its size off the shell ({within} its tolerance of "
                 f"{s['tolerance'] * 100:g}%)")

    unwrap(bpy, lod0)
    shade(lod0)
    broad = decimated(bpy, shell, BROAD_TRIANGLES, f"{name}_broad")
    shade(broad, None)
    edges_source = remeshed(bpy, raw, EDGE_VOXELS, f"{name}_edges")
    baker = Baker(bpy, lod0, s, tolerance)
    raw_materials = list(raw.data.materials) or [None]

    set_materials(raw, [emission_material(bpy, f"{name}_albedo_source",
                                          lambda n, l, m=m: source_channel(bpy, m, "Base Color", n, l))
                        for m in raw_materials])
    albedo = baker.bake(raw, f"{name}_albedo", data=False)
    set_materials(raw, [emission_material(bpy, f"{name}_metal_source",
                                          lambda n, l, m=m: mapped(n, l, source_channel(bpy, m, "Metallic", n, l),
                                                                   *METAL_RANGE))
                        for m in raw_materials])
    metal = baker.bake(raw, f"{name}_metal")

    def occlusion(nodes, links):
        node = nodes.new("ShaderNodeAmbientOcclusion")
        node.only_local = True
        node.samples = AO_SAMPLES
        node.inputs["Distance"].default_value = AO_DISTANCE * s["size_m"]
        return mapped(nodes, links, node.outputs["AO"], *CAVITY_RANGE)

    set_materials(shell, [emission_material(bpy, f"{name}_cavity_source", occlusion)])
    cavity = baker.bake(shell, f"{name}_cavity")

    def pointiness(nodes, links):
        return mapped(nodes, links, nodes.new("ShaderNodeNewGeometry").outputs["Pointiness"], *EDGE_RANGE)

    set_materials(edges_source, [emission_material(bpy, f"{name}_edge_source", pointiness)])
    edges = baker.bake(edges_source, f"{name}_edges")
    normal = baker.bake(broad, f"{name}_normal", kind="NORMAL")

    os.makedirs(os.path.dirname(job["glb"]), exist_ok=True)
    mask = condition_mask(bpy, cavity, edges, metal, f"{name}_condition")
    save_image(mask, job["condition"])
    save_image(albedo, job["albedo"])
    save_image(normal, job["normal"])
    with tempfile.TemporaryDirectory() as scratch:
        finish_material(baker.material, albedo, normal)
        for obj in (shell, broad, edges_source):
            bpy.data.objects.remove(obj, do_unlink=True)
        lods, shells, bases = [lod0], [None], {}
        for i, (target, ratio) in enumerate(zip(lod_targets(s, triangles(lod0)), s["lod_ratios"][1:]), 1):
            lod, lod_voxels = make_lod(bpy, raw, lod0, voxels, lods[-1], shells[-1], target, surface,
                                       LOD_TOLERANCE * max(error, tolerance) / ratio, bases, f"{name}_LOD{i}")
            shade(lod)
            lods.append(lod)
            shells.append(lod_voxels)
        for obj in [raw] + list(bases.values()):
            bpy.data.objects.remove(obj, do_unlink=True)
        select_only(bpy, lods, lods[0])
        # glTF Separate, with the saved PNGs as they are (keep originals),
        # then packed into the .glb with the images left as URIs.
        separate = os.path.join(scratch, name + ".gltf")
        bpy.ops.export_scene.gltf(filepath=separate, export_format="GLTF_SEPARATE", use_selection=True,
                                  export_yup=True, export_apply=True, export_materials="EXPORT",
                                  export_tangents=True, export_keep_originals=True)
        glb_with_external_images(separate, job["glb"], job["albedo"], job["normal"])
    targets = [None] + lod_targets(s, triangles(lod0))
    lines.append("  " + ", ".join(f"LOD{i}: {triangles(lod)}" + "".join(
        f" ({note})" for note in (f"from the {lod_voxels}-voxel shell" if lod_voxels else None,
                                  f"its tolerance stops it short of {target}"
                                  if target and triangles(lod) > LOD_SLACK * target else None) if note)
        for i, (lod, target, lod_voxels) in enumerate(zip(lods, targets, shells))) + " triangles")
    lines.append(f"  {s['texture_size']} px textures beside it: albedo {os.path.basename(job['albedo'])} and "
                 f"normal map {os.path.basename(job['normal'])} (referenced by the .glb), condition mask "
                 f"{os.path.basename(job['condition'])}")
    return {"status": "ok", "lines": lines, "lods": [triangles(lod) for lod in lods], "lean": lean,
            "oval": oval, "error": error / s["size_m"], "pieces": kept,
            "fragments": {"dropped": dropped, "dropped_area": round(dropped_share, 5)},
            "shadows": {"dropped": shadows, "fused": fused, "dropped_area": round(shadow_share, 5)}}


if __name__ == "__main__":
    user_args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    if user_args[:1] == ["--worker"]:
        status = worker_main(user_args[1])
    else:
        status = main()
    if status:
        sys.exit(status)

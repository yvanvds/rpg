"""Writes a dense, textured stand-in for a raw image-to-3D model, to try
tools/blender/cleanup_generated.py without a GPU run (docs/ASSET_PIPELINE.md).

    tools/blender/run.sh tools/blender/sample_dense_glb.py --out FILE.glb [--shape bust|cut_bust|braid_bust|chest|crate|box|bin|barrel|vase|boots|skirt|vest|waistcoat|shrub] [--yaw DEG] [--pitch DEG] [--levels N]

Its shapes, each about 1 unit across and centred in the unit cube, as
Pixal3D writes them:

- bust (the hair framing's): a mannequin bust (head, neck and shoulders)
  with a nose on its front and a hair cap. Its subdivided surface has about
  7,500 x 4^(levels - 3) triangles (default levels 6: about 480,000).
- cut_bust (hair): the bust, cut off across its chest on a plane that
  slants CUT_BUST_DEG down towards its back, closed flat there, as the
  images cut queue_01's busts off (#163): that cut is the largest flat
  face of its hull, which the cleanup must not stand it on.
- braid_bust (hair): the bust with one braid that falls from behind its
  left ear down behind its left shoulder, clear of its back, standing in
  for a style to one side, as queue_01's hair_long_braid_1 (#96): the braid
  spoils its symmetry, so it has no clear mirror plane (2.0-2.1% of its
  size off, over the cleanup's MIRROR_FIT of 1.5%); but measured over the
  70% of mirrored points nearest the surface, which leaves out the
  braid's mirror image, in the air, its plane near the front is 0.9-1.0%
  off, within it (at --levels 4). Its braid was thicker and lay on the
  front of the shoulder before #171: that pulled the centroid, which the
  plane goes through, aside, so both sat on MIRROR_FIT (1.5-1.6%), and
  the plane was clear in one run and not in the next.
- chest (a prop): a wooden chest with a domed lid, two brass bands and a
  brass lock on its front, as messy as a real raw model: its parts are
  separate, overlapping pieces; a fin stands out of its back on a
  non-manifold edge; its bottom has holes; a box is hidden inside it; and a
  small fragment floats above it. The brass is metallic. About 67,000 x
  4^(levels - 4) triangles (default levels 4).
- crate: a slatted crate, 0.8 m across, with brass corner posts, whose
  slats have narrow gaps between them: through its walls and lid, under
  the battens, so its shell has many tiny tunnels (49 at 256 voxels, 1 at
  192), which stop a collapse as the planks of a real raw model's
  table, crate or barrel do. About 120,000 x 4^(levels - 4) triangles
  (default levels 4).
- box: a plain box, 0.8 m wide, 0.6 m deep and high, with a band round
  it near the top, that leans as a Pixal3D model of a boxy prop can
  (#102), only more: it leans BOX_SIDE_DEG to its side (+X) and
  BOX_FRONT_DEG to its front (-Y), its walls still parallel, and its top
  tilts BOX_TILT_DEG, down towards -X. Its base is flat and level.
  About 100,000 x 4^(levels - 4) triangles (default levels 4).
- bin: an open box, 0.8 m wide, 0.6 m deep and 0.4 m high, with thick
  walls and a thin floor: a board BIN_FLOOR thick, under a voxel of
  cleanup_generated.py's 256-voxel shell, as Pixal3D models the floor of
  a crate (#111), and tilted a little (BIN_FLOOR_TILT_DEG) so it runs at
  a slant to the voxels. About 50,000 x 4^(levels - 4) triangles (default
  levels 4).
- barrel: a barrel 0.9 m high, 0.6 m across its belly and 0.5 m across
  its ends, with a rim (its staves standing BARREL_RIM above its lid, over
  the top BARREL_RIM_SHARE of its height), squashed along its depth (y)
  as Pixal3D squashed the test set's barrel (#126): its staves
  BARREL_STAVES : 1, its rim less, BARREL_RIM_RATIO : 1 (easing from one
  to the other over BARREL_EASE below the rim). Its base is flat.
  About 17,000 x 4^(levels - 4) triangles (default levels 4).
- vase: a round vase 0.5 m high, on a foot, with the image's cast shadow
  built as geometry, as Pixal3D built the test set's potion bottle's
  (#143): two flat plates on the ground beside it, apart from it, a board
  VASE_PLATE thick each: a long one in front, tilted a little, and a
  shorter one behind, lifted VASE_PLATE_LIFT off the ground. The plates
  reach further than the vase, so they make its longest side. About
  40,000 x 4^(levels - 4) triangles (default levels 4).
- boots: a pair of boots, 0.5 m high, side by side, each a separate piece,
  the left one standing on a doormat (a board BOOTS_MAT thick, as flat as a
  shadow plate, and apart from the boot, BOOTS_MAT_GAP under it). About
  30,000 x 4^(levels - 4) triangles (default levels 4).
- skirt: a round vase 0.5 m high, its paint light, on a plinth (a disc
  SKIRT_PLINTH high, narrower than the vase's belly) of a dark, cool grey,
  with the image's cast shadow fused to the plinth's foot, as Pixal3D
  fused part of the test set's potion bottle's (#144): a sheet SKIRT_SHEET
  thick on the ground, of the same grey, reaching SKIRT_REACH out from the
  plinth on one side and running into it. The plinth and the shadow are
  plain colours. About 53,000 x 4^(levels - 4) triangles (default
  levels 4).
- vest (gear): a sleeveless vest, 1 m high, as the gear framing's
  invisible man wears it (#90): a hollow tube of cloth, open at
  its neck and its hem, with two armholes, whose cloth is VEST_CLOTH thick
  (two faces that far apart, closed round its edges), as Pixal3D builds
  every thin part (#141). Remeshed as it is, at 256 voxels, it breaks up
  into lace (14% of its area breaks off); at 512 it holds. About 60,000 x
  4^(levels - 4) triangles (default levels 4).
- waistcoat (gear): the vest, its hem cut to two points in front that hang
  WAISTCOAT_DROP lower than its back, with a notch between them, as the
  test set's vest's V-front did (#145): the hem but the notch lies on one
  plane, tilted about 20 degrees, which the cleanup must not stand it on.
- shrub: a trunk under a round crown with 600 small, separate leaves around
  it, which stay fragments when remeshed: what cleanup must report as
  needing a foliage approach.

Like a Pixal3D model, it faces the camera, at +Y: it is made facing -Y,
turned by --yaw degrees about the up axis (default -215: the 35-degree
three-quarter view of the prop and hair framings, which
cleanup_generated.py undoes with 180 + 35) and tilted towards +Y by --pitch
degrees (default 15 for the chest, the box, the barrel, the vase, the
boots and the skirt, as if seen from above; 0 otherwise). It
has a painted 1024 px texture. It is never committed: write it under
asset_runs/ or a temporary directory.
"""

import argparse
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector


# The crate's slats a side, and the gap between them (m): 3.8 voxels of
# cleanup_generated.py's 256-voxel shell, so its slits stay open there,
# though the remesh thickens the slats (#111), and close in a coarser one.
CRATE_SLATS = 6
CRATE_GAP = 0.012
# How the box leans (degrees): see the docstring.
BOX_SIDE_DEG = 2.0
BOX_FRONT_DEG = 3.0
BOX_TILT_DEG = 1.5
# The bin's floor: how thick (m), and how far it tilts about x and y
# (degrees).
BIN_FLOOR = 0.002
BIN_FLOOR_TILT_DEG = (1.5, 1.0)
# The barrel: how oval its staves and its rim are (long : short), the share
# of its height its rim is, how far its staves stand above its lid and over
# how much of their height their oval eases into the rim's (m).
BARREL_STAVES = 1.2
BARREL_RIM_RATIO = 1.07
BARREL_RIM_SHARE = 0.08
BARREL_RIM = 0.04
BARREL_EASE = 0.06
# The vase's cast shadow: how thick its plates are, how far the one behind
# is lifted and how far the one in front tilts (m, m, degrees).
VASE_PLATE = 0.003
VASE_PLATE_LIFT = 0.01
VASE_PLATE_TILT_DEG = 2.0
# The boots' doormat: how thick it is, and the gap between it and the left
# boot (m).
BOOTS_MAT = 0.004
BOOTS_MAT_GAP = 0.012
# The skirt's plinth and shadow: the plinth's height, the shadow's
# thickness and how far it reaches out from the plinth (m), and their
# colour (linear RGB), the grey of the test set's shadows in shade.
SKIRT_PLINTH = 0.04
SKIRT_SHEET = 0.001
SKIRT_REACH = 0.12
SKIRT_GREY = (0.12, 0.13, 0.15)
# How far the vase's paint is lifted towards white: a light glaze, as the
# bottle's green glass was, so the grey is a shadow on it.
SKIRT_GLAZE_LIFT = 0.6
# The vest's cloth: how thick it is (m), 0.56 voxels of the 256-voxel shell,
# as Pixal3D's thin sheets are about 0.55 (#141).
VEST_CLOTH = 0.0022
# The cut bust's cut: how far it slants (degrees), and how high it crosses
# the bust's axis (m).
CUT_BUST_DEG = 25.0
CUT_BUST_AT = -0.2
# The braid bust's braid: how many locks it has, how thick each is (m), and
# where the first (behind its left ear) and the last (behind its left
# shoulder) are.
BRAID_LOCKS = 9
BRAID_LOCK = 0.035
BRAID_FROM = (0.14, 0.08, 0.12)
BRAID_TO = (0.2, 0.3, -0.22)
# The waistcoat's hem: how much lower its front points hang than its back
# (m), and the notch between them: how high it rises, and how far out to
# either side the points are (m).
WAISTCOAT_DROP = 0.12
WAISTCOAT_NOTCH = 0.1
WAISTCOAT_POINTS = 0.08


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog="sample_dense_glb.py")
    parser.add_argument("--out", required=True)
    parser.add_argument("--shape", choices=["bust", "cut_bust", "braid_bust", "chest", "crate", "box", "bin", "barrel",
                                            "vase", "boots", "skirt", "vest", "waistcoat", "shrub"], default="bust")
    parser.add_argument("--yaw", type=float, default=-215.0)
    parser.add_argument("--pitch", type=float,
                        help="default 15 for the chest, the box, the barrel, the vase, the boots and the skirt, 0 "
                             "otherwise")
    parser.add_argument("--levels", type=int, help="default 6 for the busts, 4 for the others")
    return parser.parse_args(argv)


def ellipsoid(name, location, scale, segments=48):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=segments // 2, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    return obj


def box(name, location, size):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    return obj


def cylinder(name, location, radius, depth, rotation, vertices=48):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location,
                                        rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    return obj


def texture(size=1024, lift=0.0):
    """A painted-looking pattern: soft bands of colour crossed by darker
    strokes, so a bake that misses shows; [lift] of the way to white."""
    import numpy

    v, u = numpy.mgrid[0:size, 0:size] / size
    stroke = 0.75 + 0.25 * numpy.sin(u * 60.0 + numpy.sin(v * 9.0) * 3.0)
    rgba = numpy.stack([(0.55 + 0.35 * numpy.sin(v * 6.0)) * stroke, (0.45 + 0.3 * numpy.cos(u * 5.0)) * stroke,
                        0.35 * stroke + 0.2 * v, numpy.ones_like(u)], axis=-1)
    rgba[..., :3] += lift * (1.0 - rgba[..., :3])
    image = bpy.data.images.new("sample_albedo", size, size, alpha=False)
    image.pixels.foreach_set(rgba.astype(numpy.float32).ravel())
    image.pack()
    return image


def painted(name, lift=0.0):
    material = bpy.data.materials.new(name)
    if material.node_tree is None or not material.node_tree.nodes:
        material.use_nodes = True
    node = material.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = texture(lift=lift)
    material.node_tree.links.new(node.outputs["Color"],
                                 material.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    return material


def brass():
    material = bpy.data.materials.new("brass")
    if material.node_tree is None or not material.node_tree.nodes:
        material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (0.8, 0.6, 0.15, 1.0)
    shader.inputs["Metallic"].default_value = 1.0
    return material


def join(parts):
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def subdivide(obj, levels, simple=False):
    if levels <= 0:
        return
    bpy.context.view_layer.objects.active = obj
    modifier = obj.modifiers.new("subdivide", "SUBSURF")
    modifier.subdivision_type = "SIMPLE" if simple else "CATMULL_CLARK"
    modifier.levels = modifier.render_levels = levels
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def bust(levels):
    parts = [
        ellipsoid("head", (0, 0, 0.18), (0.16, 0.19, 0.21)),
        ellipsoid("nose", (0, -0.18, 0.16), (0.03, 0.05, 0.04), 16),
        ellipsoid("hair", (0, 0.02, 0.26), (0.18, 0.21, 0.16)),
        ellipsoid("neck", (0, 0, -0.06), (0.07, 0.07, 0.12), 24),
        ellipsoid("shoulders", (0, 0, -0.22), (0.45, 0.16, 0.1)),
    ]
    obj = join(parts)
    bpy.ops.object.shade_smooth()
    subdivide(obj, levels - 3)
    obj.data.materials.append(painted("sample"))
    return obj


def cut_bust(levels):
    """The bust, cut off on the slanted plane CUT_BUST_DEG and CUT_BUST_AT
    say (down towards its back, +y) and closed flat there."""
    import bmesh

    obj = bust(levels)
    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    slant = math.radians(CUT_BUST_DEG)
    normal = Vector((0.0, math.sin(slant), math.cos(slant)))
    cut = bmesh.ops.bisect_plane(mesh, geom=mesh.verts[:] + mesh.edges[:] + mesh.faces[:],
                                 plane_co=(0.0, 0.0, CUT_BUST_AT), plane_no=normal, clear_inner=True)
    bmesh.ops.holes_fill(mesh, edges=[e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)])
    bmesh.ops.recalc_face_normals(mesh, faces=mesh.faces[:])
    mesh.to_mesh(obj.data)
    mesh.free()
    return obj


def braid_bust(levels):
    """The bust with a braid of BRAID_LOCKS locks falling from behind its
    left ear (+x) down behind its left shoulder (+y), from BRAID_FROM to
    BRAID_TO."""
    obj = bust(levels)
    locks = []
    for i in range(BRAID_LOCKS):
        t = i / (BRAID_LOCKS - 1)
        locks.append(ellipsoid(f"lock_{i}", tuple(a + (b - a) * t for a, b in zip(BRAID_FROM, BRAID_TO)),
                               (BRAID_LOCK, BRAID_LOCK, 0.8 * BRAID_LOCK), 16))
    braid = join(locks)
    bpy.ops.object.shade_smooth()
    subdivide(braid, max(levels - 4, 0))
    braid.data.materials.append(obj.data.materials[0])
    return join([obj, braid])


def chest(levels):
    """The chest, 0.9 wide (x), 0.55 deep (y) and 0.62 high (z), its lock
    on its front (-Y), with the defects the docstring lists."""
    wood = [
        box("body", (0, 0, -0.14), (0.9, 0.55, 0.34)),
        cylinder("lid", (0, 0, 0.03), 0.275, 0.88, (0, math.pi / 2, 0)),
        box("inner", (0, 0, -0.14), (0.5, 0.3, 0.2)),
        box("floating", (0.2, 0.05, 0.42), (0.04, 0.04, 0.04)),
    ]
    metal = [
        box("lock", (0, -0.29, -0.01), (0.12, 0.06, 0.14)),
        cylinder("band_left", (-0.3, 0, 0.03), 0.29, 0.06, (0, math.pi / 2, 0)),
        cylinder("band_right", (0.3, 0, 0.03), 0.29, 0.06, (0, math.pi / 2, 0)),
    ]
    for part in wood + metal:
        subdivide(part, levels, simple=True)
    # The lid is a half cylinder: cut away its lower half.
    lid = wood[1]
    import bmesh

    for part in [lid] + metal[1:]:
        mesh = bmesh.new()
        mesh.from_mesh(part.data)
        world = part.matrix_world
        doomed = [v for v in mesh.verts if (world @ v.co).z < 0.03 - 1e-4]
        bmesh.ops.delete(mesh, geom=doomed, context="VERTS")
        mesh.to_mesh(part.data)
        mesh.free()
    body = wood[0]
    mesh = bmesh.new()
    mesh.from_mesh(body.data)
    world = body.matrix_world
    # Holes in the bottom: delete a few faces there.
    bottom = [f for f in mesh.faces if (world.to_3x3() @ f.normal).z < -0.9]
    random.Random(3).shuffle(bottom)
    bmesh.ops.delete(mesh, geom=bottom[:6], context="FACES")
    # A fin on the back: one quad on an edge the body's faces already
    # share, so three faces meet there (a non-manifold edge).
    back = max((e for e in mesh.edges if e.is_manifold), key=lambda e: sum((world @ v.co).y for v in e.verts))
    a, b = back.verts
    up = Vector((0, 0.08, 0))
    fin_a = mesh.verts.new(a.co + world.inverted().to_3x3() @ up)
    fin_b = mesh.verts.new(b.co + world.inverted().to_3x3() @ up)
    mesh.faces.new((a, b, fin_b, fin_a))
    mesh.to_mesh(body.data)
    mesh.free()
    for part in wood + metal:
        part.data.materials.clear()
    wood_material, brass_material = painted("wood"), brass()
    for part in wood:
        part.data.materials.append(wood_material)
    for part in metal:
        part.data.materials.append(brass_material)
    return join(wood + metal)


def crate(levels):
    """The crate, 0.8 m each way: CRATE_SLATS slats a side, CRATE_GAP
    apart, nailed to a batten across the middle of each wall and the lid
    and to brass posts at the corners, so each gap is two slits through
    the wall."""
    half, post, thick = 0.4, 0.06, 0.03
    pitch = 2 * half / CRATE_SLATS
    wood, metal = [], []
    for corner in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
        metal.append(box(f"post{corner}", (corner[0] * (half - post / 2), corner[1] * (half - post / 2), 0),
                         (post, post, 2 * half)))
    for side in range(4):
        turn = Matrix.Rotation(side * math.pi / 2, 4, "Z")
        for i in range(CRATE_SLATS):
            z = -half + (i + 0.5) * pitch
            slat = box(f"slat{side}_{i}", turn @ Vector((0, -half + thick / 2, z)),
                       (2 * half - post, thick, pitch - CRATE_GAP))
            slat.rotation_euler.z = side * math.pi / 2
            wood.append(slat)
        batten = box(f"batten{side}", turn @ Vector((0, -half - thick / 2 + 0.004, 0)), (0.08, thick, 2 * half))
        batten.rotation_euler.z = side * math.pi / 2
        wood.append(batten)
    for i in range(CRATE_SLATS):
        x = -half + (i + 0.5) * pitch
        wood.append(box(f"lid{i}", (x, 0, half - thick / 2), (pitch - CRATE_GAP, 2 * half - post, thick)))
    wood.append(box("lid_batten", (0, 0, half + thick / 2 - 0.004), (2 * half, 0.08, thick)))
    wood.append(box("bottom", (0, 0, -half + thick / 2), (2 * half, 2 * half, thick)))
    for part in wood + metal:
        subdivide(part, levels, simple=True)
        part.data.materials.clear()
    wood_material, brass_material = painted("wood"), brass()
    for part in wood:
        part.data.materials.append(wood_material)
    for part in metal:
        part.data.materials.append(brass_material)
    return join(wood + metal)


def leaning_box(levels):
    """The box, 0.8 x 0.6 x 0.6 m, with a band round it, leaning as the
    docstring says."""
    width, depth, height = 0.8, 0.6, 0.6
    parts = [box("body", (0, 0, 0), (width, depth, height)),
             box("band", (0, 0, 0.18), (width + 0.03, depth + 0.03, 0.05))]
    for part in parts:
        subdivide(part, levels + 2, simple=True)
    obj = join(parts)
    side, front, tilt = (math.tan(math.radians(a)) for a in (BOX_SIDE_DEG, BOX_FRONT_DEG, BOX_TILT_DEG))
    for vertex in obj.data.vertices:
        x, y, z = vertex.co
        rise = z + height / 2
        vertex.co = (x + rise * side, y - rise * front, -height / 2 + rise * (height + x * tilt) / height)
    obj.data.materials.append(painted("wood"))
    return obj


def open_bin(levels):
    """The bin, 0.8 x 0.6 x 0.4 m: four walls 0.03 m thick on its base and
    a thin floor between them, 0.05 m up, as the docstring says."""
    width, depth, height, wall = 0.8, 0.6, 0.4, 0.03
    parts = [box("front", (0, -(depth - wall) / 2, 0), (width, wall, height)),
             box("back", (0, (depth - wall) / 2, 0), (width, wall, height)),
             box("left", (-(width - wall) / 2, 0, 0), (wall, depth - 2 * wall, height)),
             box("right", ((width - wall) / 2, 0, 0), (wall, depth - 2 * wall, height))]
    floor = box("floor", (0, 0, -height / 2 + 0.05), (width - wall, depth - wall, BIN_FLOOR))
    floor.rotation_euler = tuple(math.radians(a) for a in BIN_FLOOR_TILT_DEG) + (0.0,)
    parts.append(floor)
    for part in parts:
        subdivide(part, levels + 1, simple=True)
    obj = join(parts)
    obj.data.materials.append(painted("wood"))
    return obj


def oval_barrel(levels):
    """The barrel, 0.9 m high, as the docstring says: a surface of
    revolution (its belly bulging as a parabola), its rings oval along y."""
    import bmesh

    height, belly, end = 0.9, 0.3, 0.25
    wall = 0.025
    segments, rings = 32 * 2 ** (levels - 2), 15 * 2 ** (levels - 2)
    rim = height * (1 - BARREL_RIM_SHARE)

    def radius(z):
        t = z / height
        return end + (belly - end) * (1 - (2 * t - 1) ** 2)

    def ratio(z):
        eased = min(1.0, max(0.0, (rim - z) / BARREL_EASE))
        return BARREL_RIM_RATIO + (BARREL_STAVES - BARREL_RIM_RATIO) * eased

    # The profile, from the bottom's rim up the staves, over the top of the
    # rim and down its inside to the lid: (z, radius, long : short).
    profile = [(z, radius(z), ratio(z)) for z in [rim * i / rings for i in range(rings + 1)] + [(rim + height) / 2,
                                                                                               height]]
    inner = radius(height) - wall
    profile += [(height, inner, BARREL_RIM_RATIO), (height - BARREL_RIM, inner, BARREL_RIM_RATIO)]
    mesh = bmesh.new()
    loops = []
    for z, r, ratio in profile:
        loops.append([mesh.verts.new((r * math.cos(a), r * math.sin(a) / ratio, z - height / 2))
                      for a in (2 * math.pi * k / segments for k in range(segments))])
    for below, above in zip(loops, loops[1:]):
        for k in range(segments):
            mesh.faces.new((below[k], below[(k + 1) % segments], above[(k + 1) % segments], above[k]))
    for loop, z in ((loops[0], -height / 2), (loops[-1], height / 2 - BARREL_RIM)):
        centre = mesh.verts.new((0.0, 0.0, z))
        for k in range(segments):
            mesh.faces.new((loop[k], loop[(k + 1) % segments], centre))
    bmesh.ops.recalc_face_normals(mesh, faces=mesh.faces[:])
    data = bpy.data.meshes.new("barrel")
    mesh.to_mesh(data)
    mesh.free()
    obj = bpy.data.objects.new("barrel", data)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(painted("wood"))
    return obj


def vase(levels):
    """The vase, 0.5 m high, centred, its base at z -0.25, and the plates of
    its cast shadow, as the docstring says."""
    base = -0.25
    parts = [cylinder("foot", (0, 0, base + 0.015), 0.08, 0.03, (0, 0, 0)),
             ellipsoid("belly", (0, 0, base + 0.2), (0.15, 0.15, 0.18)),
             cylinder("neck", (0, 0, base + 0.42), 0.05, 0.16, (0, 0, 0))]
    for part in parts:
        subdivide(part, levels - 2, simple=True)
    plates = [box("shadow_front", (0.04, -0.27, base + VASE_PLATE / 2), (0.3, 0.12, VASE_PLATE)),
              box("shadow_back", (-0.02, 0.24, base + VASE_PLATE_LIFT + VASE_PLATE / 2), (0.16, 0.1, VASE_PLATE))]
    plates[0].rotation_euler = (math.radians(VASE_PLATE_TILT_DEG), 0.0, 0.0)
    for plate in plates:
        subdivide(plate, levels + 1, simple=True)
    obj = join(parts + plates)
    obj.data.materials.append(painted("glaze"))
    return obj


def boots(levels):
    """The pair of boots, 0.5 m high, centred, the left one on its doormat,
    as the docstring says."""
    base, lift = -0.25, BOOTS_MAT + BOOTS_MAT_GAP
    parts = [box("mat", (-0.1, -0.02, base + BOOTS_MAT / 2), (0.24, 0.4, BOOTS_MAT))]
    for x, z in ((-0.1, base + lift), (0.1, base)):
        parts += [box("shaft", (x, 0.04, z + (0.5 - lift) / 2), (0.11, 0.13, 0.5 - lift)),
                  box("foot", (x, -0.05, z + 0.04), (0.11, 0.3, 0.08))]
    for part in parts:
        subdivide(part, levels + 1, simple=True)
    obj = join(parts)
    obj.data.materials.append(painted("leather"))
    return obj


def plain(name, colour):
    material = bpy.data.materials.new(name)
    if material.node_tree is None or not material.node_tree.nodes:
        material.use_nodes = True
    material.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = tuple(colour) + (1.0,)
    return material


def skirt(levels):
    """The vase on its plinth, 0.5 m high, centred, its base at z -0.25,
    with the shadow fused to the plinth's foot, as the docstring says."""
    base = -0.25
    vase = [ellipsoid("belly", (0, 0, base + SKIRT_PLINTH + 0.17), (0.13, 0.13, 0.17)),
            cylinder("neck", (0, 0, base + 0.4), 0.045, 0.2, (0, 0, 0))]
    stone = [cylinder("plinth", (0, 0, base + SKIRT_PLINTH / 2), 0.1, SKIRT_PLINTH, (0, 0, 0))]
    shadow = box("shadow", (0.05 + SKIRT_REACH / 2, -0.04, base + SKIRT_SHEET / 2),
                 (0.1 + SKIRT_REACH, 0.14, SKIRT_SHEET))
    for part in vase + stone:
        subdivide(part, levels - 2, simple=True)
    subdivide(shadow, levels + 1, simple=True)
    glaze, grey = painted("glaze", SKIRT_GLAZE_LIFT), plain("slate", SKIRT_GREY)
    for part in vase:
        part.data.materials.append(glaze)
    for part in stone + [shadow]:
        part.data.materials.append(grey)
    return join(vase + stone + [shadow])


def vest(levels, pointed=False):
    """The vest, 1 m high, centred, as the docstring says: a tube round an
    invisible torso (oval across, broadest at the chest), open at its neck
    and its hem, with an armhole in each side; its cloth VEST_CLOTH thick,
    closed round its edges. [pointed]: the waistcoat's hem (see
    WAISTCOAT_DROP), the tube's rings easing from it to the level neck."""
    import bmesh

    height, segments, rings = 1.0, 32 * 2 ** (levels - 2), 32 * 2 ** (levels - 2)

    def hem(x, a):
        """The hem's height over a level one at [x], [a] round the tube:
        sloping down from the back to the front points, with the notch."""
        drop = WAISTCOAT_DROP * (1 - math.sin(a)) / 2
        if math.sin(a) < 0 and abs(x) < WAISTCOAT_POINTS:
            drop -= WAISTCOAT_NOTCH * (1 - abs(x) / WAISTCOAT_POINTS)
        return -drop

    mesh = bmesh.new()
    loops = []
    for i in range(rings + 1):
        t = i / rings
        # Narrow at the neck, broadest at the chest, a little in at the waist.
        across = 0.26 + 0.1 * math.sin(math.pi * min(1.0, 1.25 * (1 - t))) + 0.02 * t
        deep = 0.16 + 0.04 * math.sin(math.pi * (1 - t))
        loops.append([mesh.verts.new((across * math.cos(a), deep * math.sin(a),
                                      height * (t - 0.5) + (1 - t) * (hem(across * math.cos(a), a) if pointed else 0)))
                      for a in (2 * math.pi * k / segments for k in range(segments))])
    for below, above in zip(loops, loops[1:]):
        for k in range(segments):
            mesh.faces.new((below[k], below[(k + 1) % segments], above[(k + 1) % segments], above[k]))
    # The armholes: the sides (+x and -x) of the upper third, an oval each.
    doomed = [face for face in mesh.faces
              if ((face.calc_center_median().z - 0.22) / 0.16) ** 2
              + (abs(face.calc_center_median().y) / 0.1) ** 2 < 1.0]
    bmesh.ops.delete(mesh, geom=doomed, context="FACES")
    bmesh.ops.recalc_face_normals(mesh, faces=mesh.faces[:])
    data = bpy.data.meshes.new("vest")
    mesh.to_mesh(data)
    mesh.free()
    obj = bpy.data.objects.new("vest", data)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    solidify = obj.modifiers.new("cloth", "SOLIDIFY")
    solidify.thickness = VEST_CLOTH
    solidify.offset = 0.0
    solidify.use_rim = True
    bpy.ops.object.modifier_apply(modifier=solidify.name)
    obj.data.materials.append(painted("cloth"))
    return obj


def shrub():
    rng = random.Random(7)
    parts = [cylinder("trunk", (0, 0, -0.27), 0.05, 0.36, (0, 0, 0), 16),
             ellipsoid("crown", (0, 0, 0.1), (0.2, 0.2, 0.2), 32)]
    for i in range(600):
        direction = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.6, 1))).normalized()
        leaf = box(f"leaf{i}", Vector((0, 0, 0.1)) + direction * rng.uniform(0.25, 0.45), (0.03, 0.015, 0.008))
        leaf.rotation_euler = (rng.uniform(0, math.pi), rng.uniform(0, math.pi), rng.uniform(0, math.pi))
        parts.append(leaf)
    obj = join(parts)
    obj.data.materials.append(painted("leaves"))
    return obj


def main():
    args = parse_args()
    bpy.ops.wm.read_homefile(use_empty=True)
    if args.shape == "bust":
        obj = bust(6 if args.levels is None else args.levels)
    elif args.shape == "cut_bust":
        obj = cut_bust(6 if args.levels is None else args.levels)
    elif args.shape == "braid_bust":
        obj = braid_bust(6 if args.levels is None else args.levels)
    elif args.shape == "chest":
        obj = chest(4 if args.levels is None else args.levels)
    elif args.shape == "crate":
        obj = crate(4 if args.levels is None else args.levels)
    elif args.shape == "box":
        obj = leaning_box(4 if args.levels is None else args.levels)
    elif args.shape == "bin":
        obj = open_bin(4 if args.levels is None else args.levels)
    elif args.shape == "barrel":
        obj = oval_barrel(4 if args.levels is None else args.levels)
    elif args.shape == "vase":
        obj = vase(4 if args.levels is None else args.levels)
    elif args.shape == "boots":
        obj = boots(4 if args.levels is None else args.levels)
    elif args.shape == "skirt":
        obj = skirt(4 if args.levels is None else args.levels)
    elif args.shape in ("vest", "waistcoat"):
        obj = vest(4 if args.levels is None else args.levels, pointed=args.shape == "waistcoat")
    else:
        obj = shrub()
    pitch = args.pitch if args.pitch is not None else (
        15.0 if args.shape in ("chest", "box", "barrel", "vase", "boots", "skirt") else 0.0)
    obj.data.transform(Matrix.Rotation(math.radians(-pitch), 4, "X") @ Matrix.Rotation(math.radians(args.yaw), 4, "Z"))
    triangles = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(args.out), export_format="GLB", export_yup=True,
                              use_selection=True)
    print(f"sample_dense_glb.py: wrote {args.out}: a {args.shape}, {triangles} triangles, turned {args.yaw} deg, "
          f"tilted {pitch} deg")


if __name__ == "__main__":
    main()

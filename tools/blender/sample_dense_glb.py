"""Writes a dense, textured stand-in for a raw image-to-3D model, to try
tools/blender/cleanup_generated.py without a GPU run (docs/ASSET_PIPELINE.md).

    tools/blender/run.sh tools/blender/sample_dense_glb.py --out FILE.glb [--shape bust|chest|shrub] [--yaw DEG] [--pitch DEG] [--levels N]

Its shapes, each about 1 unit across and centred in the unit cube, as
Pixal3D writes them:

- bust (the hair framing's): a mannequin bust (head, neck and shoulders)
  with a nose on its front and a hair cap. Its subdivided surface has about
  7,500 x 4^(levels - 3) triangles (default levels 6: about 480,000).
- chest (a prop): a wooden chest with a domed lid, two brass bands and a
  brass lock on its front, as messy as a real raw model: its parts are
  separate, overlapping pieces; a fin stands out of its back on a
  non-manifold edge; its bottom has holes; a box is hidden inside it; and a
  small fragment floats above it. The brass is metallic. About 67,000 x
  4^(levels - 4) triangles (default levels 4).
- shrub: a trunk under a round crown with 600 small, separate leaves around
  it, which stay fragments when remeshed: what cleanup must report as
  needing a foliage approach.

Like a Pixal3D model, it faces the camera, at +Y: it is made facing -Y,
turned by --yaw degrees about the up axis (default -215: the 35-degree
three-quarter view of the prop and hair framings, which
cleanup_generated.py undoes with 180 + 35) and tilted towards +Y by --pitch
degrees (default 15 for the chest, as if seen from above; 0 otherwise). It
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


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog="sample_dense_glb.py")
    parser.add_argument("--out", required=True)
    parser.add_argument("--shape", choices=["bust", "chest", "shrub"], default="bust")
    parser.add_argument("--yaw", type=float, default=-215.0)
    parser.add_argument("--pitch", type=float, help="default 15 for the chest, 0 otherwise")
    parser.add_argument("--levels", type=int, help="default 6 for the bust, 4 for the chest")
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


def texture(size=1024):
    """A painted-looking pattern: soft bands of colour crossed by darker
    strokes, so a bake that misses shows."""
    import numpy

    v, u = numpy.mgrid[0:size, 0:size] / size
    stroke = 0.75 + 0.25 * numpy.sin(u * 60.0 + numpy.sin(v * 9.0) * 3.0)
    rgba = numpy.stack([(0.55 + 0.35 * numpy.sin(v * 6.0)) * stroke, (0.45 + 0.3 * numpy.cos(u * 5.0)) * stroke,
                        0.35 * stroke + 0.2 * v, numpy.ones_like(u)], axis=-1)
    image = bpy.data.images.new("sample_albedo", size, size, alpha=False)
    image.pixels.foreach_set(rgba.astype(numpy.float32).ravel())
    image.pack()
    return image


def painted(name):
    material = bpy.data.materials.new(name)
    if material.node_tree is None or not material.node_tree.nodes:
        material.use_nodes = True
    node = material.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = texture()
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
    elif args.shape == "chest":
        obj = chest(4 if args.levels is None else args.levels)
    else:
        obj = shrub()
    pitch = args.pitch if args.pitch is not None else (15.0 if args.shape == "chest" else 0.0)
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

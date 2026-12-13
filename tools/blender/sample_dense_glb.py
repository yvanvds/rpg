"""Writes a dense, textured stand-in for a raw image-to-3D model, to try
tools/blender/cleanup_generated.py without a GPU run (docs/ASSET_PIPELINE.md).

    tools/blender/run.sh tools/blender/sample_dense_glb.py --out FILE.glb [--yaw DEG] [--levels N]

The model is shaped like images_to_3d.py's output for the hair framing: a
mannequin bust (head, neck and shoulders) with a nose on its front and a
hair cap, about 1 unit across and centred in the unit cube, as Pixal3D
writes them. It faces -Y turned by --yaw degrees about the up axis (default
-35, the hair framing's three-quarter view), so cleanup_generated.py has to
turn it back. Its subdivided surface has about 7,500 x 4^(levels - 3)
triangles (default levels 6: about 480,000) and a painted 1024 px texture.
It is never committed: write it under asset_runs/ or a temporary directory.
"""

import argparse
import math
import os
import sys

import bpy
from mathutils import Matrix


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog="sample_dense_glb.py")
    parser.add_argument("--out", required=True)
    parser.add_argument("--yaw", type=float, default=-35.0)
    parser.add_argument("--levels", type=int, default=6)
    return parser.parse_args(argv)


def ellipsoid(name, location, scale, segments=48):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=segments // 2, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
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


def main():
    args = parse_args()
    bpy.ops.wm.read_homefile(use_empty=True)
    parts = [
        ellipsoid("head", (0, 0, 0.18), (0.16, 0.19, 0.21)),
        ellipsoid("nose", (0, -0.18, 0.16), (0.03, 0.05, 0.04), 16),
        ellipsoid("hair", (0, 0.02, 0.26), (0.18, 0.21, 0.16)),
        ellipsoid("neck", (0, 0, -0.06), (0.07, 0.07, 0.12), 24),
        ellipsoid("shoulders", (0, 0, -0.22), (0.45, 0.16, 0.1)),
    ]
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    bust = bpy.context.active_object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.shade_smooth()
    modifier = bust.modifiers.new("subdivide", "SUBSURF")
    modifier.levels = modifier.render_levels = max(0, args.levels - 3)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    bust.data.transform(Matrix.Rotation(math.radians(args.yaw), 4, "Z"))
    material = bpy.data.materials.new("sample")
    material.use_nodes = True
    node = material.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = texture()
    material.node_tree.links.new(node.outputs["Color"],
                                 material.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    bust.data.materials.append(material)
    triangles = sum(len(p.vertices) - 2 for p in bust.data.polygons)
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(args.out), export_format="GLB", export_yup=True)
    print(f"sample_dense_glb.py: wrote {args.out}: {triangles} triangles, turned {args.yaw} deg")


if __name__ == "__main__":
    main()

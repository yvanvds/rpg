"""Turns the raw models of the AI asset pipeline into game assets
(docs/ASSET_PIPELINE.md).

    tools/blender/run.sh tools/blender/cleanup_generated.py --batch asset_batches/hair_01.json [--in DIR] [--out DIR] [--only ID]... [--all] [--force] [--dry-run]

For every raw model images_to_3d.py made (<in>, by default
<data>/<batch>/models/<id>_<n>.glb, Draco-compressed, where <data> is
$RPG_ASSET_DATA, else asset_runs/ in the repo), it:

1. joins its meshes and turns it to face -Y (Blender's front, glTF's +Z),
   undoing the framing preset's view_yaw_deg;
2. scales it so the longest side of its bounding box is the asset's size_m
   (its kind's, in tools/asset_pipeline/kinds.json, unless the batch entry
   gives one), at 1 unit = 1 m, and puts its origin at the base or the
   centre of that box, as the kind says;
3. decimates it to the kind's triangle budget (LOD0), unwraps that, and
   bakes the raw model's base colour onto it at the kind's texture size
   (Cycles, selected to active). Metallic and roughness are not kept: the
   material is matte (roughness 1, metallic 0), for the painterly shaders;
4. decimates LOD0 further to the kind's lod_ratios, sharing its texture;
5. writes one .glb with the meshes <id>_<n>_LOD0, _LOD1, … to <out> (by
   default assets/generated/<batch>/), and prints each LOD's triangles and
   size.

Asset IDs are the raw files' names (<id>_<n>). It builds the ones named with
--only, all with --all, else those missing or draft in
tools/asset_manifest.json, refuses to overwrite an approved one without
--force, and lists what it writes as draft (docs/DESIGN.md, "Asset
lifecycle"). With --out elsewhere than the default, the manifest is not
read or written.

--dry-run validates the batch, finds the raw models and prints the plan; it
also runs outside Blender (python3 tools/blender/cleanup_generated.py
--batch … --dry-run), with no GPU.

The raw model's orientation is an assumption until a real run checks it: that
images_to_3d.py's models face the camera that took the image along -Y, as the
canonical view of Pixal3D's README does. The runbook says how to check it,
and --yaw-offset corrects it.
"""

import argparse
import math
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "asset_pipeline"))
import asset_manifest  # noqa: E402
import batch as batches  # noqa: E402

PROG = "cleanup_generated.py"
GENERATED = os.path.join(batches.REPO, "assets", "generated")
# The cage pushed out from LOD0 when baking, and how far the rays reach, as a
# share of the asset's size.
CAGE = 0.02
RAY = 0.05
BAKE_SAMPLES = 4
BAKE_MARGIN = 8
UV_ANGLE = 66.0
UV_MARGIN = 0.004
# Decimating overshoots or undershoots a little; it tries this often to land
# within the budget.
DECIMATE_TRIES = 6
# Vertices closer than this share of the model's size are one vertex.
WELD = 1e-5


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--batch", required=True, help="the batch file, e.g. asset_batches/hair_01.json")
    parser.add_argument("--in", dest="raw_dir", help="the raw models (default <$RPG_ASSET_DATA, else asset_runs/>/<batch>/models)")
    parser.add_argument("--out", help="where the assets go (default assets/generated/<batch>)")
    parser.add_argument("--yaw-offset", type=float, default=0.0,
                        help="degrees to turn every model about the up axis after undoing the framing's view")
    parser.add_argument("--dry-run", action="store_true", help="validate and print the plan; write nothing")
    asset_manifest.add_arguments(parser)
    return parser.parse_args(argv)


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
        if image is None:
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
        "triangles": [max(4, round(kind["triangles"] * ratio)) for ratio in kind["lod_ratios"]],
        "texture_size": kind["texture_size"],
        "size_m": asset.get("size_m", kind["size_m"]),
        "origin": kind["origin"],
        "yaw_deg": framing["view_yaw_deg"] + yaw_offset,
    }


# --- Blender ----------------------------------------------------------------------


def triangles(obj):
    return sum(len(poly.vertices) - 2 for poly in obj.data.polygons)


def select_only(bpy, objects, active):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = active


def import_raw(bpy, path):
    """The raw model's meshes, joined into one object with its transforms
    applied; everything else it brought is deleted."""
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    if not meshes:
        sys.exit(f"{PROG}: {path} has no mesh")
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
    the surface is connected again; decimating a mesh of loose faces would
    tear it apart. UVs are per corner, so they survive."""
    import bmesh

    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    size = max(obj.dimensions) or 1.0
    bmesh.ops.remove_doubles(mesh, verts=mesh.verts[:], dist=WELD * size)
    mesh.to_mesh(obj.data)
    mesh.free()


def normalise(bpy, obj, s):
    """Turns [obj] to face -Y, scales it to size_m and moves its origin to
    the base or centre of its bounding box, all applied to the mesh."""
    from mathutils import Matrix, Vector

    obj.data.transform(Matrix.Rotation(math.radians(s["yaw_deg"]), 4, "Z"))
    points = [v.co for v in obj.data.vertices]
    low = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    high = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    scale = s["size_m"] / max(high - low)
    pivot = (low + high) / 2
    if s["origin"] == "base":
        pivot.z = low.z
    obj.data.transform(Matrix.Scale(scale, 4) @ Matrix.Translation(-pivot))
    obj.data.update()


def triangulate(bpy, obj):
    import bmesh

    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    bmesh.ops.triangulate(mesh, faces=mesh.faces[:])
    mesh.to_mesh(obj.data)
    mesh.free()


def decimate(bpy, obj, budget):
    """Collapses [obj] to at most [budget] triangles (and close to it)."""
    triangulate(bpy, obj)
    for _ in range(DECIMATE_TRIES):
        count = triangles(obj)
        if count <= budget:
            return
        modifier = obj.modifiers.new("decimate", "DECIMATE")
        modifier.decimate_type = "COLLAPSE"
        modifier.ratio = budget / count * 0.995
        select_only(bpy, [obj], obj)
        bpy.ops.object.modifier_apply(modifier=modifier.name)
        triangulate(bpy, obj)
    if triangles(obj) > budget:
        sys.exit(f"{PROG}: could not decimate {obj.name} to {budget} triangles ({triangles(obj)})")


def copy_object(bpy, obj, name):
    new = obj.copy()
    new.data = obj.data.copy()
    new.name = new.data.name = name
    bpy.context.scene.collection.objects.link(new)
    return new


def unwrap(bpy, obj):
    while obj.data.uv_layers:
        obj.data.uv_layers.remove(obj.data.uv_layers[0])
    obj.data.uv_layers.new(name="UVMap")
    select_only(bpy, [obj], obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(UV_ANGLE), island_margin=UV_MARGIN)
    bpy.ops.object.mode_set(mode="OBJECT")


def matte_material(bpy, name, image):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    shader = nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = 1.0
    shader.inputs["Metallic"].default_value = 0.0
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    nodes.active = texture
    return material


def link_albedo(material):
    """Connects the baked image to the base colour, after the bake (before
    it, the bake would read the image it writes)."""
    nodes = material.node_tree.nodes
    texture = next(node for node in nodes if node.type == "TEX_IMAGE")
    material.node_tree.links.new(texture.outputs["Color"], nodes.get("Principled BSDF").inputs["Base Color"])


def bake(bpy, raw, lod0, s, name, scratch):
    """Bakes [raw]'s base colour onto [lod0]'s new UVs; returns the image,
    saved and packed so the .glb carries it."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = BAKE_SAMPLES
    scene.render.bake.margin = BAKE_MARGIN
    size = s["texture_size"]
    image = bpy.data.images.new(f"{name}_albedo", size, size, alpha=False)
    lod0.data.materials.clear()
    lod0.data.materials.append(matte_material(bpy, name, image))
    select_only(bpy, [raw, lod0], lod0)
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True,
                        cage_extrusion=CAGE * s["size_m"], max_ray_distance=RAY * s["size_m"],
                        margin=BAKE_MARGIN)
    link_albedo(lod0.data.materials[0])
    image.filepath_raw = os.path.join(scratch, f"{name}_albedo.png")
    image.file_format = "PNG"
    image.save()
    image.pack()
    return image


def clean(bpy, raw_path, out_path, s, name):
    """Cleans one raw model up and writes it; returns its report lines."""
    bpy.ops.wm.read_homefile(use_empty=True)
    raw = import_raw(bpy, raw_path)
    raw_triangles = triangles(raw)
    normalise(bpy, raw, s)
    lods = [copy_object(bpy, raw, f"{name}_LOD0")]
    decimate(bpy, lods[0], s["triangles"][0])
    unwrap(bpy, lods[0])
    with tempfile.TemporaryDirectory() as scratch:
        bake(bpy, raw, lods[0], s, name, scratch)
        bpy.data.objects.remove(raw, do_unlink=True)
        for i, budget in enumerate(s["triangles"][1:], 1):
            lod = copy_object(bpy, lods[0], f"{name}_LOD{i}")
            decimate(bpy, lod, budget)
            lods.append(lod)
        os.makedirs(os.path.dirname(out_path), exist_ok=True)
        select_only(bpy, lods, lods[0])
        bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLB", use_selection=True,
                                  export_yup=True, export_apply=True, export_materials="EXPORT")
    size = [max(v.co[axis] for v in lods[0].data.vertices) - min(v.co[axis] for v in lods[0].data.vertices)
            for axis in range(3)]
    lines = [f"{name}: raw {raw_triangles} triangles -> {out_path}",
             f"  size {size[0]:.3f} x {size[1]:.3f} x {size[2]:.3f} m (x, y, z; z up), "
             f"origin at the {s['origin']}, albedo {s['texture_size']} px"]
    for i, lod in enumerate(lods):
        lines.append(f"  LOD{i}: {triangles(lod)} triangles (budget {s['triangles'][i]})")
    return lines


def main():
    args = parse_args()
    batch = batches.load_or_exit(PROG, args.batch)
    raw_dir = os.path.abspath(args.raw_dir or os.path.join(batches.DEFAULT_OUT, batch.name, batches.MODELS))
    default_out = os.path.join(GENERATED, batch.name)
    out_dir = os.path.abspath(args.out or default_out)
    raws = raw_models(batch, raw_dir)
    print(f"{PROG}: {batches.summary(batch)}; {len(raws)} raw models in {raw_dir}")
    outputs = {stem: os.path.join(out_dir, stem + ".glb") for stem in raws}
    if out_dir == default_out:
        manifest = asset_manifest.Manifest()
        owned = {stem: [asset_manifest.res_path(path)] for stem, path in outputs.items()}
        if not owned and args.only:
            sys.exit(f"{PROG}: no raw model for {', '.join(args.only)} in {raw_dir}")
        build = manifest.select(PROG, owned, args) if owned else []
    else:
        manifest = None
        unknown = [stem for stem in args.only if stem not in raws]
        if unknown:
            sys.exit(f"{PROG}: no raw model for {', '.join(unknown)} in {raw_dir}")
        build = [stem for stem in raws if stem in args.only or not args.only]
    for stem in build:
        image, _path = raws[stem]
        s = settings(batch, image, args.yaw_offset)
        print(f"  {stem} ({s['kind']}): LODs {s['triangles']} triangles, {s['texture_size']} px albedo, "
              f"{s['size_m']} m, origin at the {s['origin']}, turned {s['yaw_deg']} deg -> {outputs[stem]}")
    if args.dry_run:
        if not raws:
            print(f"{PROG}: no raw models yet: run images_to_3d.py and fetch its models/ first")
        print(f"{PROG}: dry run; nothing written")
        return 0
    import bpy

    for stem in build:
        image, path = raws[stem]
        for line in clean(bpy, path, outputs[stem], settings(batch, image, args.yaw_offset), stem):
            print(line)
        if manifest is not None:
            manifest.record([asset_manifest.res_path(outputs[stem])], asset_manifest.tool_path(__file__))
    return 0


if __name__ == "__main__":
    status = main()
    if status:
        sys.exit(status)

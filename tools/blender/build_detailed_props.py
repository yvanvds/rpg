"""Builds a prop of the AI asset pipeline again from its raw scan in more detail than
tools/blender/cleanup_generated.py does, with textures that say how it answers the light
(docs/design/art-direction.md, "The painterly prop material"):

    tools/blender/run.sh tools/blender/build_detailed_props.py [--only ID]... [--all] [--force] [--in DIR] [--out DIR]

The prop is turned and scaled as the cleanup does it, and takes the place of the cleanup's in
assets/generated/<batch>/, with five files:

- <id>.glb: from a finer shell, with PROPS' number of triangles. Godot makes its levels of detail at import.
- <id>_albedo.webp, and <id>_normal.webp: a normal map of the raw model itself, not of a simplified one.
- <id>_surface.webp: R how open to the sky each place is, G its roughness, B its metal, from the raw model.
- <id>_condition.webp: where wear shows, as the cleanup's (R cavities, G edges, B metal).

How it looks is in its material, <id>.tres, which is written by hand and which the .glb.import file puts on
the model: painterly_prop.gdshader with these textures and the numbers that suit it. PROPS with "glass" get a
second one, <id>_glass.tres, for the panes: painterly_glass.gdshader.

To do the same with another prop, add it to PROPS, build it, write its material, and take the cleanup's
files away.

--in is where the raw models are (by default <batch>/models in $RPG_ASSET_DATA, else in asset_runs/); it only
reads there. Needs no GPU.
"""

import argparse
import os
import sys

import bmesh
import bpy
import numpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_manifest  # noqa: E402
import cleanup_generated as cleanup  # noqa: E402

PROG = "build_detailed_props.py"
REPO = cleanup.batches.REPO
SUFFIXES = (".glb", "_albedo.webp", "_normal.webp", "_surface.webp", "_condition.webp")

# The shell is a voxel remesh this many voxels across (the cleanup's 256), simplified to "triangles". The scan
# takes some places of the chest's wood for metal: with "brown_is_wood", what is brown is none (its green under
# BROWN of its red). With "glass", what is pale and without colour is glass: it lies between the first two
# shares of the prop's height, and nearer to its middle than the third.
PROPS = {
    "chest_ironbound_1": {"batch": "test3d_01", "triangles": 16000, "brown_is_wood": True},
    "lantern_brass_1": {"batch": "test3d_01", "triangles": 24000, "glass": (0.12, 0.55, 0.15)},
}
BROWN = (0.62, 0.78)
SHELL_VOXELS = 512
TEXTURE_SIZE = 2048
CONDITION_SIZE = 1024
WEBP_QUALITY = 92
# What counts as metal for the condition mask, from none to all of it.
METAL = (0.35, 0.65)
# Glass is at least this bright, and its colours are less than this share apart.
GLASS_PALE = 0.3
GLASS_COLOUR = 0.25


def files(out_dir, name):
    return [os.path.join(out_dir, name + suffix) for suffix in SUFFIXES]


def save(image, path, quality=WEBP_QUALITY):
    image.filepath_raw = path
    image.file_format = "WEBP"
    image.save(quality=quality)


def smooth(values, low, high):
    share = numpy.clip((values - low) / (high - low), 0.0, 1.0)
    return share * share * (3.0 - 2.0 * share)


def pixels(image):
    values = numpy.zeros(image.size[0] * image.size[1] * 4, dtype=numpy.float32)
    image.pixels.foreach_get(values)
    return values.reshape(-1, 4)


def channels(name, *values):
    """An image of the three [values], each one number a pixel."""
    size = round(len(values[0]) ** 0.5)
    image = bpy.data.images.new(name, size, size, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    rgba = numpy.stack([*values, numpy.ones_like(values[0])], axis=-1)
    image.pixels.foreach_set(numpy.clip(rgba, 0.0, 1.0).astype(numpy.float32).ravel())
    return image


def split_glass(model, name, colour, where, size_m):
    """Gives the faces of [model] that have glass, [where] PROPS says, a material of their own; the inner side of
    the glass goes, and what is not glass there gets a back, as it is seen through the glass now. Returns how
    many faces have glass."""
    mesh = model.data
    glass = cleanup.new_material(bpy, name + "_glass")
    mesh.materials.append(glass)
    size = round(len(colour) ** 0.5)
    most, least = colour[:, :3].max(1), colour[:, :3].min(1)
    grey = colour[:, :3] @ numpy.array([0.2126, 0.7152, 0.0722], dtype=numpy.float32)
    pale = ((grey > GLASS_PALE) & (most - least < GLASS_COLOUR * numpy.maximum(most, 1e-3))).reshape(size, size)
    uvs = mesh.uv_layers.active.data
    low, high, reach = (share * size_m for share in where)
    panes, inner, backs = [], [], []
    for polygon in mesh.polygons:
        if not (low < polygon.center.z < high and polygon.center.xy.length < reach):
            continue
        corners = numpy.array([uvs[loop].uv[:] for loop in polygon.loop_indices])
        # The corners, a little inwards, and the middle.
        points = numpy.concatenate([corners * 0.8 + corners.mean(0) * 0.2, corners.mean(0)[None]])
        at = numpy.clip((points * size).astype(int), 0, size - 1)
        outwards = polygon.normal.xy.dot(polygon.center.xy) > 0.0
        if not pale[at[:, 1], at[:, 0]].any():
            # Not what lies under the glass or over it, such as the burner: that is whole.
            if polygon.center.xy.length > reach * 0.5:
                backs.append(polygon.index)
        elif outwards:
            panes.append(polygon.index)
            polygon.material_index = 1
        else:
            inner.append(polygon.index)
    work = bmesh.new()
    work.from_mesh(mesh)
    work.faces.ensure_lookup_table()
    gone = [work.faces[index] for index in inner]
    copies = bmesh.ops.duplicate(work, geom=[work.faces[index] for index in backs])["geom"]
    bmesh.ops.reverse_faces(work, faces=[face for face in copies if isinstance(face, bmesh.types.BMFace)])
    bmesh.ops.delete(work, geom=gone, context="FACES")
    work.to_mesh(mesh)
    work.free()
    return len(panes)


def build(name, raw_dir, out_dir):
    batch = cleanup.batches.load(os.path.join(REPO, "asset_batches", PROPS[name]["batch"] + ".json"))
    image = next(image for image in batch.images() if image["stem"] == name)
    s = dict(cleanup.settings(batch, image, 0.0), texture_size=TEXTURE_SIZE)
    glb, albedo_path, normal_path, surface_path, condition_path = files(out_dir, name)

    bpy.ops.wm.read_homefile(use_empty=True)
    raw = cleanup.import_raw(bpy, os.path.join(raw_dir, name + ".glb"))
    rotation, how, _walls = cleanup.orient(bpy, raw, s)
    cleanup.normalise(raw, rotation, s)
    raw_triangles = cleanup.triangles(raw)
    cleanup.shade(raw, None)

    shell = cleanup.remeshed(bpy, raw, SHELL_VOXELS, name + "_shell")
    cleanup.drop_fragments(shell)
    cleanup.triangulate(shell)
    model = cleanup.decimated(bpy, shell, PROPS[name]["triangles"], name)
    model.name = model.data.name = name
    cleanup.unwrap(bpy, model)
    cleanup.shade(model, 40.0)
    rounded = cleanup.remeshed(bpy, raw, cleanup.EDGE_VOXELS, name + "_edges")

    baker = cleanup.Baker(bpy, model, s, 0.002 * s["size_m"])
    materials = list(raw.data.materials) or [None]

    def bake(socket, data=True):
        cleanup.set_materials(raw, [cleanup.emission_material(
            bpy, f"{name}_{socket}", lambda n, l, m=m: cleanup.source_channel(bpy, m, socket, n, l)) for m in materials])
        return baker.bake(raw, f"{name}_{socket}", data=data)

    def bake_of(source, what, make):
        cleanup.set_materials(source, [cleanup.emission_material(bpy, f"{name}_{what}", make)])
        return pixels(baker.bake(source, f"{name}_{what}"))[:, 0]

    def occlusion(nodes, _links):
        node = nodes.new("ShaderNodeAmbientOcclusion")
        node.only_local = True
        node.samples = cleanup.AO_SAMPLES
        node.inputs["Distance"].default_value = cleanup.AO_DISTANCE * s["size_m"]
        return node.outputs["AO"]

    def edge(nodes, links):
        return cleanup.mapped(nodes, links, nodes.new("ShaderNodeNewGeometry").outputs["Pointiness"], *cleanup.EDGE_RANGE)

    albedo = bake("Base Color", data=False)
    rough, metal = pixels(bake("Roughness"))[:, 0], pixels(bake("Metallic"))[:, 0]
    normal = baker.bake(raw, name + "_normal", kind="NORMAL")
    open_sky = bake_of(shell, "occlusion", occlusion)
    edges = bake_of(rounded, "edges", edge)

    colour = pixels(albedo)
    if PROPS[name].get("brown_is_wood"):
        metal = metal * smooth(colour[:, 1] / numpy.maximum(colour[:, 0], 1e-3), *BROWN)
    save(albedo, albedo_path)
    save(normal, normal_path)
    save(channels(name + "_surface", open_sky, rough, metal), surface_path)
    condition = channels(name + "_condition", 1.0 - smooth(open_sky, *sorted(cleanup.CAVITY_RANGE)), edges,
                         smooth(metal, *METAL))
    condition.scale(CONDITION_SIZE, CONDITION_SIZE)
    save(condition, condition_path)

    cleanup.set_materials(model, [cleanup.new_material(bpy, name)])
    panes = 0
    if "glass" in PROPS[name]:
        panes = split_glass(model, name, colour, PROPS[name]["glass"], s["size_m"])
    cleanup.select_only(bpy, [model], model)
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_materials="EXPORT", export_image_format="NONE",
                              export_tangents=True)
    print(f"{PROG}: {name}: {raw_triangles} triangles -> {cleanup.triangles(model)}"
          + (f", {panes} of them glass" if panes else "") + f"; {how}")


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--in", dest="raw_dir", help="the raw models")
    parser.add_argument("--out", help="where the props go (default assets/generated/<batch>)")
    asset_manifest.add_arguments(parser)
    return parser.parse_args(argv)


def main():
    args = parse_args()
    data = os.environ.get("RPG_ASSET_DATA") or os.path.join(REPO, "asset_runs")
    unknown = [name for name in args.only or [] if name not in PROPS]
    if unknown:
        sys.exit(f"{PROG}: no prop \"{unknown[0]}\" (expected one of {', '.join(PROPS)})")
    folders = {name: args.out or os.path.join(cleanup.GENERATED, prop["batch"]) for name, prop in PROPS.items()}
    chosen, manifest = args.only or list(PROPS), None
    if not args.out:
        manifest = asset_manifest.Manifest()
        owned = {name: [asset_manifest.res_path(path) for path in files(folders[name], name)] for name in PROPS}
        chosen = manifest.select(PROG, owned, args)
    for name in chosen:
        os.makedirs(folders[name], exist_ok=True)
        raw_dir = args.raw_dir or os.path.join(data, PROPS[name]["batch"], "models")
        build(name, raw_dir, folders[name])
        if manifest is not None:
            batch = cleanup.batches.load(os.path.join(REPO, "asset_batches", PROPS[name]["batch"] + ".json"))
            image = next(image for image in batch.images() if image["stem"] == name)
            manifest.record(owned[name], asset_manifest.tool_path(__file__),
                            cleanup.provenance(batch, image, os.path.dirname(raw_dir)))


if __name__ == "__main__":
    main()

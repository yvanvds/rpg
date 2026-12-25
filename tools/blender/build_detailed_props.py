"""Builds a prop of the AI asset pipeline again from its raw scan in more detail than
tools/blender/cleanup_generated.py does, with textures that say how it answers the light
(docs/design/art-direction.md, "The painterly prop material"):

    tools/blender/run.sh tools/blender/build_detailed_props.py [--only ID]... [--all] [--force] [--in DIR] [--out DIR]
        [--keep DIR]

The prop is turned and scaled as the cleanup does it, and takes the place of the cleanup's in
assets/generated/<batch>/, with five files:

- <id>.glb: from a finer shell, with PROPS' number of triangles. Godot makes its levels of detail at import.
- <id>_albedo.webp, and <id>_normal.webp: a normal map of the raw model itself, not of a simplified one.
- <id>_surface.webp: R how open to the sky each place is, G its roughness, B its metal, from the raw model.
- <id>_condition.webp: where wear shows, as the cleanup's (R cavities, G edges, B metal).

How it looks is in its material, <id>.tres, which the .glb.import file puts on the model:
painterly_prop.gdshader with these textures and the numbers that suit it. PROPS with "glass" get a second one,
<id>_glass.tres, for the panes: painterly_glass.gdshader. The tool starts the materials and the import files when
they are not there; from then on they are changed by hand.

To do the same with another prop, add it to PROPS, build it, set its material's numbers, take the cleanup's files
away, and look at it (tools/render_light_review.gd). What the scan says wrong of a place, such as a wooden stump
that is metal, goes in its "parts". A build takes a minute or two and up to 7 GB of memory; with --keep DIR the
next one changes only the materials, in seconds.

--in is where the raw models are (by default <batch>/models in $RPG_ASSET_DATA, else in asset_runs/); it only
reads there. Needs no GPU.
"""

import argparse
import os
import resource
import sys
import time

import bmesh
import bpy
import numpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import asset_manifest  # noqa: E402
import cleanup_generated as cleanup  # noqa: E402

PROG = "build_detailed_props.py"
REPO = cleanup.batches.REPO
SUFFIXES = (".glb", "_albedo.webp", "_normal.webp", "_surface.webp", "_condition.webp")


def chest_bands(t):
    """The frames round the chest's ends, their panels left out, and the rail right round it."""
    lid, foot = t.z > 0.6, t.z < 0.12
    ends = ((t.x < numpy.select([lid, foot], [0.151, 0.147], 0.127))
            | (t.x > numpy.select([lid, foot], [0.881, 0.858], 0.877)))
    arch = ((t.y - 0.49) / 0.395) ** 2 + ((t.z - 0.62) / 0.315) ** 2 < 1.0
    panel = (lid & arch) | (~lid & (t.y > 0.16) & (t.y < 0.8))
    up = t.z + 0.03 * t.x
    return (ends & ~panel) | ((up > 0.525) & (up < 0.612))


# What was painted as wood, as dark iron: as light and dark as it was painted. The chest's material makes metal
# redder, for its lock.
CHEST_IRON = {"metal": 1.0, "rough": lambda t: 0.95 - 0.5 * t.light,
              "colour": lambda t: t.light[:, None] * numpy.array([0.6, 0.65, 0.6]) + [0.09, 0.1, 0.09]}


# The shell is a voxel remesh SHELL_VOXELS across (the cleanup's 256), simplified to "triangles". The textures are
# TEXTURE_SIZE, or "texture" pixels a side: half for what is small or thin, where that is as many a centimetre. With
# "glass", what is pale and without colour is glass: it lies between the first two shares of the prop's height,
# and nearer to its middle than the third.
#
# "parts" is what the scan got wrong: which places (see Texels), and what "metal", "rough" and "colour" are there.
# They are changed in order.
PROPS = {
    "chest_ironbound_1": {"batch": "test3d_01", "triangles": 16000, "parts": [
        (lambda t: t.brown > 0.0, {"metal": lambda t: t.metal * (1.0 - t.brown)}),
        # Its bands are painted as wood in the source image, and are iron.
        (lambda t: chest_bands(t) & (t.metal < 0.5), CHEST_IRON)]},
    "lantern_brass_1": {"batch": "test3d_01", "triangles": 24000, "glass": (0.12, 0.55, 0.15)},
    # The blade is steel all over, its grip leather.
    "sword_longsword_1": {"batch": "test3d_01", "triangles": 6000, "texture": 1024, "parts": [
        (lambda t: t.x > 0.2, {"metal": 1.0})]},
    **{name: dict(prop, batch="test3d_02", raw="models_draco") for name, prop in {
        # Its stump is wood.
        "anvil_1": {"triangles": 8000, "parts": [
            (lambda t: t.z < 0.4, {"metal": 0.0, "rough": lambda t: numpy.maximum(t.rough, 0.75)}),
            # A highlight painted on it.
            (lambda t: (t.z < 0.38) & (t.blue > 0.78 * t.red) & (t.light > 0.3), {
                "colour": lambda t: t.light[:, None] * [0.75, 0.5, 0.4]})]},
        "axe_battle_1": {"triangles": 5000, "texture": 1024, "parts": [
            (lambda t: t.grey > 0.6, {"metal": 1.0, "rough": lambda t: 0.75 - 0.6 * t.light})]},
        "barrel_oak_1": {"triangles": 10000},
        "bed_straw_1": {"triangles": 16000},
        "bookshelf_1": {"triangles": 16000},
        "boots_leather_1": {"triangles": 10000, "texture": 1024, "parts": [
            (lambda t: t.metal < 0.75, {"metal": 0.0})]},
        "bow_recurve_1": {"triangles": 5000, "texture": 1024},
        "chair_wooden_1": {"triangles": 8000},
        "clockwork_device_1": {"triangles": 24000, "parts": [(lambda t: t.z >= 0.0, {"metal": 1.0})]},
        # The rings its ropes hang in are iron.
        "crate_wooden_1": {"triangles": 10000, "parts": [
            (lambda t: t.blue > 0.62 * t.red, {"metal": 1.0, "rough": 0.5})]},
        # The scan is only half sure of their buckles.
        "gloves_leather_1": {"triangles": 10000, "texture": 1024, "parts": [
            (lambda t: (t.metal > 0.2) & (t.grey > 0.55), {"metal": 1.0})]},
        # Its frame is brass, its lenses glass, the rest leather.
        "goggles_brass_1": {"triangles": 10000, "texture": 1024, "parts": [
            (lambda t: t.y >= 0.0, {"metal": 0.0}),
            (lambda t: (t.y < 0.4) & (t.rough > 0.3) & (t.rough < 0.62) & (t.green > 0.55 * t.red)
             & (t.blue < 0.7 * t.red) & (t.light > 0.42), {"metal": 1.0}),
            # Highlights painted on the lenses, which are as smooth as the rest of them.
            (lambda t: (t.y < 0.3) & (t.grey > 0.7), {"rough": 0.2})]},
        "hat_wide_brim_1": {"triangles": 8000, "texture": 1024},
        # Rusty iron, not gilt.
        "key_ornate_1": {"triangles": 5000, "texture": 1024, "parts": [
            (lambda t: t.rust > 0.0, {
                "metal": lambda t: t.metal * (1.0 - 0.9 * t.rust),
                "rough": lambda t: t.rough + (0.9 - t.rough) * t.rust,
                "colour": lambda t: t.colour * (1.0 - t.rust[:, None] * [0.45, 0.57, 0.5])})]},
        "mushroom_cluster_1": {"triangles": 12000},
        "pistol_flintlock_1": {"triangles": 10000, "texture": 1024},
        # The scan has lost the green liquid of its source image: it stands to just under the neck.
        "potion_bottle_1": {"triangles": 6000, "texture": 1024, "parts": [
            (lambda t: (t.rough < 0.3) & (t.z < 0.55), {
                "colour": lambda t: t.light[:, None] * (numpy.array([0.1, 0.5, 0.1]) + 0.9 * t.z[:, None] ** 2)}),
            (lambda t: (t.rough < 0.3) & (t.z >= 0.55) & (t.z < 0.565), {"colour": [0.62, 0.95, 0.55]})]},
        # Its moss is a glaring green.
        "rock_mossy_1": {"triangles": 8000, "parts": [
            (lambda t: (t.green > 1.12 * t.red) & (t.blue < 0.5 * t.green), {
                "rough": 1.0, "colour": lambda t: t.colour * numpy.array([0.95, 0.68, 1.0]) + [0.0, 0.0, 0.06]})]},
        # Its shaft is wood, its crystal smooth.
        "staff_wizard_1": {"triangles": 6000, "texture": 1024, "parts": [
            (lambda t: t.metal >= 0.0, {"metal": 0.0}),
            (lambda t: t.blue > t.red, {"rough": 0.1})]},
        # Only its brackets and nails are iron.
        "table_tavern_1": {"triangles": 10000, "parts": [
            (lambda t: (t.metal < 0.75) | (t.grey < 0.55), {"metal": 0.0})]},
        "tome_arcane_1": {"triangles": 6000, "texture": 1024},
        "workbench_tinker_1": {"triangles": 16000},
    }.items()},
}
SHELL_VOXELS = 512
TEXTURE_SIZE = 2048
WEBP_QUALITY = 92
# What Texels calls brown: from none to all of it, by how much of its red its green is.
BROWN = (0.78, 0.62)
# And what it calls rust, by how much of its red its blue is.
RUST = (0.45, 0.8)
# What counts as metal for the condition mask, from none to all of it.
METAL = (0.35, 0.65)
# Glass is at least this bright, and its colours are less than this share apart.
GLASS_PALE = 0.3
GLASS_COLOUR = 0.25

# What a prop starts with: the settings Godot imports it with, and its material.
IMPORT_TEXTURE = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=true
compress/normal_map={normal}
mipmaps/generate=true
process/fix_alpha_border=false
detect_3d/compress_to=0
"""
IMPORT_MODEL = """[remap]

importer="scene"
type="PackedScene"

[params]

_subresources={{
"materials": {{
{materials}
}}
}}
"""
IMPORT_MATERIAL = """"{material}": {{
"use_external/enabled": true,
"use_external/fallback_path": "{path}",
"use_external/path": "{path}"
}}"""
MATERIAL = """[gd_resource type="ShaderMaterial" format=3]

[ext_resource type="Shader" path="res://scenes/world/painterly_prop.gdshader" id="1_shader"]
[ext_resource type="Texture2D" path="{stem}_albedo.webp" id="2_albedo"]
[ext_resource type="Texture2D" path="{stem}_normal.webp" id="3_normal"]
[ext_resource type="Texture2D" path="{stem}_surface.webp" id="4_surface"]
[ext_resource type="Texture2D" path="{stem}_condition.webp" id="5_condition"]

[resource]
render_priority = 0
shader = ExtResource("1_shader")
shader_parameter/albedo_texture = ExtResource("2_albedo")
shader_parameter/normal_texture = ExtResource("3_normal")
shader_parameter/surface_texture = ExtResource("4_surface")
shader_parameter/condition_mask = ExtResource("5_condition")
"""
GLASS_MATERIAL = """[gd_resource type="ShaderMaterial" format=3]

[ext_resource type="Shader" path="res://scenes/world/painterly_glass.gdshader" id="1_shader"]
[ext_resource type="Texture2D" path="{stem}_condition.webp" id="2_condition"]

[resource]
render_priority = 0
shader = ExtResource("1_shader")
shader_parameter/condition_mask = ExtResource("2_condition")
"""


def start(out_dir, name):
    """Writes the prop's import settings and materials that are not there yet."""
    stem = asset_manifest.res_path(os.path.join(out_dir, name))
    materials = {name: MATERIAL}
    if "glass" in PROPS[name]:
        materials[name + "_glass"] = GLASS_MATERIAL
    folder = stem[:-len(name)]
    texts = {material + ".tres": text.format(stem=stem) for material, text in materials.items()}
    texts[name + ".glb.import"] = IMPORT_MODEL.format(materials=",\n".join(
        IMPORT_MATERIAL.format(material=material, path=f"{folder}{material}.tres") for material in materials))
    for suffix in SUFFIXES[1:]:
        texts[name + suffix + ".import"] = IMPORT_TEXTURE.format(normal=int(suffix == "_normal.webp"))
    for file, text in texts.items():
        path = os.path.join(out_dir, file)
        if file.endswith(".glb.import") and os.path.exists(path):
            # The cleanup's model was imported with its own material.
            with open(path) as f:
                old = f.read()
            with open(path, "w") as f:
                f.write(old.replace("_subresources={}\n", text[text.index("_subresources"):]))
        if not os.path.exists(path):
            with open(path, "w") as f:
                f.write(text)


def files(out_dir, name):
    return [os.path.join(out_dir, name + suffix) for suffix in SUFFIXES]


def save(image, path, size):
    if image.size[0] != size:
        image.scale(size, size)
    image.filepath_raw = path
    image.file_format = "WEBP"
    image.save(quality=WEBP_QUALITY)


def memory(what):
    print(f"{PROG}:   {what}: {resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1e6:.1f} GB at most, "
          f"{time.process_time():.0f} s", flush=True)


def smooth(values, low, high):
    share = numpy.clip((values - low) / (high - low), 0.0, 1.0)
    return share * share * (3.0 - 2.0 * share)


def pixels(image):
    values = numpy.zeros(image.size[0] * image.size[1] * 4, dtype=numpy.float32)
    image.pixels.foreach_get(values)
    return values.reshape(-1, 4)


def channels(name, *values, data=True):
    """An image of the three [values], each one number a pixel."""
    size = round(len(values[0]) ** 0.5)
    image = bpy.data.images.new(name, size, size, alpha=False)
    if data:
        image.colorspace_settings.name = "Non-Color"
    rgba = numpy.stack([*values, numpy.ones_like(values[0])], axis=-1)
    image.pixels.foreach_set(numpy.clip(rgba, 0.0, 1.0).astype(numpy.float32).ravel())
    return image


class Texels:
    """What was baked, a number for each pixel: where it is (x to the right, y to the back, z up, as shares of the
    prop's bounds), its colour, and how rough and how much of a metal it is."""

    def __init__(self, bakes):
        self.x, self.y, self.z = bakes["at"].T
        self.colour = bakes["colour"].copy()
        self.rough, self.metal = bakes["rough"][:, 0].copy(), bakes["metal"][:, 0].copy()
        self.red, self.green, self.blue = bakes["colour"].T
        self.light = bakes["colour"].max(1)
        self.grey = bakes["colour"].min(1) / numpy.maximum(self.light, 1e-3)
        self.rust = 1.0 - smooth(self.blue / numpy.maximum(self.red, 1e-3), *RUST)
        self.brown = smooth(-self.green / numpy.maximum(self.red, 1e-3), -BROWN[0], -BROWN[1])

    def change(self, where, what):
        for name, value in what.items():
            values = value(self) if callable(value) else value
            getattr(self, name)[where] = values[where] if isinstance(values, numpy.ndarray) else values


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


def model_and_bakes(name, raw_dir, s):
    """The model in the open scene, and by name what is baked from the raw one: colour, normal, rough, metal,
    sky (how open to it), edges and at (where it is, as shares of the model's bounds)."""
    raw = cleanup.import_raw(bpy, os.path.join(raw_dir, name + ".glb"))
    raw_triangles = cleanup.triangles(raw)
    raw, how, *_shadows = cleanup.placed(bpy, raw, s, name)
    cleanup.shade(raw, None)
    memory("placed")

    shell = cleanup.remeshed(bpy, raw, SHELL_VOXELS, name + "_shell")
    cleanup.drop_fragments(shell)
    cleanup.triangulate(shell)
    memory("shell")
    model = cleanup.decimated(bpy, shell, PROPS[name]["triangles"], name)
    model.name = model.data.name = name
    memory("decimated")
    cleanup.unwrap(bpy, model)
    cleanup.shade(model, 40.0)
    rounded = cleanup.remeshed(bpy, raw, cleanup.EDGE_VOXELS, name + "_edges")

    baker = cleanup.Baker(bpy, model, s, 0.002 * s["size_m"])
    materials = list(raw.data.materials) or [None]
    bakes = {}

    def keep(what, source, **options):
        # Cycles would build all that is in the scene, for gigabytes.
        for other in bpy.context.scene.objects:
            other.hide_render = other not in (source, model)
        image = baker.bake(source, f"{name}_{what}", **options)
        values = pixels(image)[:, :3]
        # What is exact stays so: in 8 bits a place is a step of the chest's bands off.
        exact = options.get("exact")
        bakes[what] = values.astype(numpy.float16) if exact else (values * 255.0 + 0.5).astype(numpy.uint8)
        bpy.data.images.remove(image)
        memory(what)

    def bake(what, socket, data=True):
        cleanup.set_materials(raw, [cleanup.emission_material(
            bpy, f"{name}_{what}", lambda n, l, m=m: cleanup.source_channel(bpy, m, socket, n, l)) for m in materials])
        keep(what, raw, data=data)

    def bake_of(source, what, make, **options):
        cleanup.set_materials(source, [cleanup.emission_material(bpy, f"{name}_{what}", make)])
        keep(what, source, **options)

    def occlusion(nodes, _links):
        node = nodes.new("ShaderNodeAmbientOcclusion")
        node.only_local = True
        node.samples = cleanup.AO_SAMPLES
        node.inputs["Distance"].default_value = cleanup.AO_DISTANCE * s["size_m"]
        return node.outputs["AO"]

    def edge(nodes, links):
        return cleanup.mapped(nodes, links, nodes.new("ShaderNodeNewGeometry").outputs["Pointiness"], *cleanup.EDGE_RANGE)

    def place(nodes, links):
        node = nodes.new("ShaderNodeMapRange")
        node.data_type = "FLOAT_VECTOR"
        co = cleanup.points(raw)
        node.inputs[7].default_value, node.inputs[8].default_value = co.min(0), co.max(0)
        links.new(nodes.new("ShaderNodeNewGeometry").outputs["Position"], node.inputs[6])
        return node.outputs[1]

    bake("colour", "Base Color", data=False)
    bake("rough", "Roughness")
    bake("metal", "Metallic")
    keep("normal", raw, kind="NORMAL")
    bake_of(shell, "sky", occlusion)
    bpy.data.objects.remove(shell, do_unlink=True)
    bake_of(rounded, "edges", edge)
    bake_of(raw, "at", place, exact=True)
    for other in (raw, rounded):
        bpy.data.objects.remove(other, do_unlink=True)
    cleanup.set_materials(model, [cleanup.new_material(bpy, name)])
    print(f"{PROG}: {name}: {raw_triangles} triangles -> {cleanup.triangles(model)}; {how}")
    return model, bakes


def build(name, raw_dir, out_dir, keep_dir):
    batch = cleanup.batches.load(os.path.join(REPO, "asset_batches", PROPS[name]["batch"] + ".json"))
    image = next(image for image in batch.images() if image["stem"] == name)
    s = dict(cleanup.settings(batch, image, 0.0), texture_size=TEXTURE_SIZE)
    glb, albedo_path, normal_path, surface_path, condition_path = files(out_dir, name)

    kept = [os.path.join(keep_dir, name + suffix) for suffix in (".blend", ".npz")] if keep_dir else []
    if kept and all(map(os.path.exists, kept)):
        bpy.ops.wm.open_mainfile(filepath=kept[0])
        model, bakes = bpy.data.objects[name], dict(numpy.load(kept[1]))
    else:
        bpy.ops.wm.read_homefile(use_empty=True)
        model, bakes = model_and_bakes(name, raw_dir, s)
        if kept:
            os.makedirs(keep_dir, exist_ok=True)
            bpy.ops.outliner.orphans_purge(do_recursive=True)
            bpy.ops.wm.save_as_mainfile(filepath=kept[0])
            numpy.savez(kept[1], **bakes)

    bakes = {what: values.astype(numpy.float32) / (255.0 if values.dtype == numpy.uint8 else 1.0)
             for what, values in bakes.items()}
    open_sky = bakes["sky"][:, 0]
    texels = Texels(bakes)
    for where, what in PROPS[name].get("parts", []):
        texels.change(where(texels), what)
    colour, rough, metal = texels.colour, texels.rough, texels.metal
    size = PROPS[name].get("texture", TEXTURE_SIZE)
    save(channels(name + "_albedo", *colour.T, data=False), albedo_path, size)
    save(channels(name + "_normal", *bakes["normal"].T), normal_path, size)
    save(channels(name + "_surface", open_sky, rough, metal), surface_path, size)
    save(channels(name + "_condition", 1.0 - smooth(open_sky, *sorted(cleanup.CAVITY_RANGE)), bakes["edges"][:, 0],
                  smooth(metal, *METAL)), condition_path, size // 2)

    panes = 0
    if "glass" in PROPS[name]:
        panes = split_glass(model, name, colour, PROPS[name]["glass"], s["size_m"])
    cleanup.select_only(bpy, [model], model)
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_materials="EXPORT", export_image_format="NONE",
                              export_tangents=True)
    print(f"{PROG}: {name}: {cleanup.triangles(model)} triangles" + (f", {panes} of them glass" if panes else ""))


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--in", dest="raw_dir", help="the raw models")
    parser.add_argument("--out", help="where the props go (default assets/generated/<batch>)")
    parser.add_argument("--keep", metavar="DIR", help="keep the model and what was baked there, and start from "
                        "what an earlier run kept: to change only what PROPS says of the materials, in seconds")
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
        raw_dir = args.raw_dir or os.path.join(data, PROPS[name]["batch"], PROPS[name].get("raw", "models"))
        build(name, raw_dir, folders[name], args.keep)
        if manifest is not None:
            batch = cleanup.batches.load(os.path.join(REPO, "asset_batches", PROPS[name]["batch"] + ".json"))
            image = next(image for image in batch.images() if image["stem"] == name)
            start(folders[name], name)
            manifest.record(owned[name], asset_manifest.tool_path(__file__),
                            cleanup.provenance(batch, image, os.path.dirname(raw_dir)))


if __name__ == "__main__":
    main()

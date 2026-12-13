"""Smoke test for the headless Blender and MPFB toolchain (docs/DESIGN.md,
"Tech choices").

Creates a default MPFB human, adds MPFB's built-in game-engine rig, exports it
as a .glb to a temporary directory (nothing is written to the repo) and prints
the vertex, bone and blend-shape counts read back from the exported file.

    tools/blender/run.sh tools/blender/smoke_mpfb.py [--keep DIR]

--keep DIR writes the .glb to DIR instead of a temporary directory that is
deleted afterwards, e.g. to check that it imports into Godot. Exits non-zero
when MPFB is not installed or the export is missing its skeleton.
"""

import argparse
import importlib
import json
import os
import struct
import sys
import tempfile

import bpy

RIG = "game_engine"


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(prog="smoke_mpfb.py")
    parser.add_argument("--keep", metavar="DIR", help="write the .glb here and keep it")
    return parser.parse_args(argv)


def mpfb_module(name):
    """Imports MPFB's `services.<name>` from whichever extension repository holds it."""
    for repo in ("blender_org", "user_default"):
        try:
            return importlib.import_module(f"bl_ext.{repo}.mpfb.services.{name}")
        except ImportError:
            continue
    sys.exit(
        "smoke_mpfb.py: the MPFB extension is not installed or not enabled. Install it with\n"
        "  blender --online-mode --command extension install --sync --enable mpfb"
    )


def read_glb_json(path):
    """Returns the JSON chunk of a binary glTF file."""
    with open(path, "rb") as glb:
        magic, _version, _length = struct.unpack("<4sII", glb.read(12))
        if magic != b"glTF":
            sys.exit(f"smoke_mpfb.py: {path} is not a binary glTF file")
        chunk_length, chunk_type = struct.unpack("<I4s", glb.read(8))
        if chunk_type != b"JSON":
            sys.exit(f"smoke_mpfb.py: {path} has no JSON chunk first")
        return json.loads(glb.read(chunk_length))


def glb_counts(gltf):
    """Vertex, bone and blend-shape counts of an exported glTF document."""
    accessors = gltf.get("accessors", [])
    vertices = 0
    blend_shapes = 0
    for mesh in gltf.get("meshes", []):
        primitives = mesh.get("primitives", [])
        for primitive in primitives:
            vertices += accessors[primitive["attributes"]["POSITION"]]["count"]
        if primitives:
            blend_shapes += len(primitives[0].get("targets", []))
    bones = sum(len(skin.get("joints", [])) for skin in gltf.get("skins", []))
    return vertices, bones, blend_shapes


def export_glb(path):
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=False,
        export_skins=True,
        export_morph=True,
        export_animations=False,
        export_apply=False,
    )


def main():
    args = parse_args()
    human_service = mpfb_module("humanservice").HumanService
    export_service = mpfb_module("exportservice").ExportService

    # An empty scene, so the export holds the human and its rig only.
    bpy.ops.wm.read_homefile(use_empty=True)

    basemesh = human_service.create_human()
    rig = human_service.add_builtin_rig(basemesh, RIG)
    if rig is None:
        sys.exit(f"smoke_mpfb.py: MPFB has no built-in rig '{RIG}'")
    # Drops the helper geometry (and the modifier that hides it), keeping the
    # shape keys, as MPFB's own export does.
    export_service.bake_modifiers_remove_helpers(basemesh, bake_masks=True)

    out_dir = args.keep or tempfile.mkdtemp(prefix="smoke_mpfb_")
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, "smoke_mpfb.glb")
    try:
        export_glb(path)
        vertices, bones, blend_shapes = glb_counts(read_glb_json(path))
    finally:
        if not args.keep:
            if os.path.exists(path):
                os.remove(path)
            os.rmdir(out_dir)

    print(f"smoke_mpfb: rig={RIG} vertices={vertices} bones={bones} blend_shapes={blend_shapes}")
    if args.keep:
        print(f"smoke_mpfb: kept {path}")
    if vertices == 0 or bones == 0:
        sys.exit("smoke_mpfb.py: the exported .glb has no mesh or no skeleton")


main()

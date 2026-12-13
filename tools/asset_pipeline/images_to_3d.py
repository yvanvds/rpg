#!/usr/bin/env python3
"""Image to 3D for the AI asset pipeline (docs/ASSET_PIPELINE.md), with
Pixal3D.

    python3 tools/asset_pipeline/images_to_3d.py asset_batches/hair_01.json [--out DIR] [--dry-run] [--force]

Turns every image still in <out>/<batch>/ (the ones the owner kept after
culling) into <out>/<batch>/models/<id>_<n>.glb, a raw, dense, textured
model for tools/blender/cleanup_generated.py. It skips an image whose model
is already there, unless --force. The pipeline is loaded once for the whole
batch.

It runs on the instance setup_instance.sh prepared: Pixal3D's code in
$PIXAL3D_DIR (default /workspace/Pixal3D), run from its Python environment,
and its weights in $PIXAL3D_WEIGHTS (default /workspace/weights/Pixal3D).

Only permissively licensed weights are used (docs/DESIGN.md, "AI pipeline
licences"): Pixal3D's pipeline.json names RMBG-2.0 (non-commercial) for
background removal, so this script loads it from a copy of that file,
pipeline_rpg.json, that names the MIT BiRefNet weights instead; and it
gives Pixal3D the framing preset's field of view, so the non-commercial
MoGe-2 model that would estimate one is never loaded.

--dry-run validates the batch and prints the plan: which images, which
settings, which models it would load. It needs only the standard library.
"""

import copy
import json
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import batch as batches  # noqa: E402

PROG = "images_to_3d.py"
RPG_CONFIG = "pipeline_rpg.json"
# Background removal: the original BiRefNet weights (MIT), not RMBG-2.0.
REMBG_MODEL = "ZhengPeng7/BiRefNet"
# The image features: DINOv3 (the DINOv3 License). Pixal3D's inference.py
# loads this ungated mirror of facebook/dinov3-vitl16-pretrain-lvd1689m;
# pass --dinov3-model facebook/dinov3-vitl16-pretrain-lvd1689m with
# HF_TOKEN set to load Meta's gated original instead.
DINOV3_MODEL = "camenduru/dinov3-vitl16-pretrain-lvd1689m"
# Weights whose licence is non-commercial; the run refuses to load them.
REFUSED = ("briaai/", "moge")
# Pixal3D's inference.py settings: the conditioning image's resolution, and
# the dense model it writes (faces, texture side).
IMAGE_RESOLUTION = 512
RAW_FACES = 1_000_000
RAW_TEXTURE = 4096
SAMPLERS = {
    "sparse_structure": {"steps": 12, "guidance_strength": 7.5, "guidance_rescale": 0.7, "rescale_t": 5.0},
    "shape_slat": {"steps": 12, "guidance_strength": 7.5, "guidance_rescale": 0.5, "rescale_t": 3.0},
    "tex_slat": {"steps": 12, "guidance_strength": 1.0, "guidance_rescale": 0.0, "rescale_t": 3.0},
}
# inference.py's turn from Pixal3D's frame to glTF's.
TO_GLTF = [[-1, 0, 0, 0], [0, 0, -1, 0], [0, -1, 0, 0], [0, 0, 0, 1]]


def model_path(run_dir, image):
    return os.path.join(run_dir, batches.MODELS, image["stem"] + ".glb")


def write_config(weights, rembg_model):
    """Writes pipeline_rpg.json next to Pixal3D's pipeline.json, with the
    background remover replaced; returns its name."""
    with open(os.path.join(weights, "pipeline.json")) as f:
        config = json.load(f)
    config["args"]["rembg_model"] = {"name": "BiRefNet", "args": {"model_name": rembg_model}}
    text = json.dumps(config, indent=4)
    for refused in REFUSED:
        if refused in text.lower():
            sys.exit(f"{PROG}: {RPG_CONFIG} would still load \"{refused}\" weights, whose licence is "
                     "non-commercial; see docs/DESIGN.md, \"AI pipeline licences\"")
    with open(os.path.join(weights, RPG_CONFIG), "w") as f:
        f.write(text)
    return RPG_CONFIG


def load_pipeline(args):
    """Pixal3D's pipeline, set up as its inference.py does, from
    pipeline_rpg.json and with the DINOv3 model given."""
    sys.path.insert(0, args.pixal3d_dir)
    import inference as pixal3d  # Pixal3D's inference.py

    config_file = write_config(args.weights, args.rembg_model)
    base = pixal3d.Pixal3DImageTo3DPipeline

    class Pipeline(base):
        @classmethod
        def from_pretrained(cls, path, config_file=config_file):
            return super().from_pretrained(path, config_file)

    pixal3d.Pixal3DImageTo3DPipeline = Pipeline
    configs = copy.deepcopy(pixal3d.IMAGE_COND_CONFIGS)
    for config in configs.values():
        config["model_name"] = args.dinov3_model
    pixal3d.IMAGE_COND_CONFIGS = configs
    return pixal3d, pixal3d.init_pipeline(args.weights, low_vram=args.low_vram)


def camera(pixal3d, torch, fov_deg):
    """Pixal3D's camera parameters for a field of view, as inference.py
    works them out for --fov."""
    angle = math.radians(fov_deg)
    distance = pixal3d.distance_from_fov(angle, torch.tensor([-1.0, 0.0, 0.0]),
                                         torch.tensor([0, IMAGE_RESOLUTION - 1]), 1.0,
                                         IMAGE_RESOLUTION)["distance_from_x"]
    return {"camera_angle_x": angle, "distance": distance, "mesh_scale": 1.0}


def main():
    parser = batches.parser(__doc__.splitlines()[0])
    parser.add_argument("--force", action="store_true", help="remake models that are already there")
    parser.add_argument("--pixal3d-dir", default=os.environ.get("PIXAL3D_DIR", "/workspace/Pixal3D"),
                        help="Pixal3D's code (default: $PIXAL3D_DIR or /workspace/Pixal3D)")
    parser.add_argument("--weights", default=os.environ.get("PIXAL3D_WEIGHTS", "/workspace/weights/Pixal3D"),
                        help="Pixal3D's weights (default: $PIXAL3D_WEIGHTS or /workspace/weights/Pixal3D)")
    parser.add_argument("--dinov3-model", default=DINOV3_MODEL, help=f"default {DINOV3_MODEL}")
    parser.add_argument("--rembg-model", default=REMBG_MODEL, help=f"default {REMBG_MODEL}")
    parser.add_argument("--resolution", type=int, choices=(1024, 1536), default=1536,
                        help="Pixal3D's cascade resolution (default 1536)")
    parser.add_argument("--low-vram", action="store_true",
                        help="Pixal3D's low-VRAM mode: about 10-12 GB instead of about 18, slower")
    args = parser.parse_args()
    for name in (args.dinov3_model, args.rembg_model):
        if any(refused in name.lower() for refused in REFUSED):
            sys.exit(f"{PROG}: {name}: its licence is non-commercial; see docs/DESIGN.md, "
                     "\"AI pipeline licences\"")

    batch = batches.load_or_exit(PROG, args.batch)
    run_dir = batch.run_dir(args.out)
    kept = batches.kept_images(batch, run_dir)
    todo = [image for image in kept if args.force or not os.path.exists(model_path(run_dir, image))]
    print(f"{PROG}: {batches.summary(batch)}")
    print(f"{PROG}: {len(kept)} images kept in {run_dir}/; {len(todo)} to turn into models, "
          f"{len(kept) - len(todo)} already done")
    print(f"{PROG}: Pixal3D at {args.resolution}{' (low VRAM)' if args.low_vram else ''}; "
          f"background removal {args.rembg_model}; image features {args.dinov3_model}; "
          "field of view from the framing preset, so MoGe-2 is never loaded")
    if args.dry_run:
        if not kept:
            print(f"{PROG}: no images in {run_dir}/ yet: run generate_images.py and cull first")
        for image in todo:
            framing = batch.config.framings[image["asset"]["framing"]]
            print(f"  {image['stem']}.png -> {os.path.relpath(model_path(run_dir, image), run_dir)}  "
                  f"seed {image['seed']}, field of view {framing['fov_deg']} deg")
        print(f"{PROG}: dry run; nothing loaded or written")
        return 0
    if not todo:
        return 0
    for path in (args.pixal3d_dir, os.path.join(args.weights, "pipeline.json")):
        if not os.path.exists(path):
            sys.exit(f"{PROG}: {path} is missing; run tools/asset_pipeline/setup_instance.sh first")

    import numpy
    import torch
    from PIL import Image

    pixal3d, pipeline = load_pipeline(args)
    import o_voxel

    batches.ensure_dir(os.path.join(run_dir, batches.MODELS))
    manifest = batches.read_manifest(run_dir)
    manifest.setdefault("models", {})
    started = time.time()
    for i, image in enumerate(todo, 1):
        framing = batch.config.framings[image["asset"]["framing"]]
        prepared = pipeline.preprocess_image(Image.open(os.path.join(run_dir, image["stem"] + ".png")))
        torch.manual_seed(image["seed"])
        meshes, (_shape, _tex, res) = pipeline.run(
            prepared, camera_params=camera(pixal3d, torch, framing["fov_deg"]), seed=image["seed"],
            sparse_structure_sampler_params=SAMPLERS["sparse_structure"],
            shape_slat_sampler_params=SAMPLERS["shape_slat"], tex_slat_sampler_params=SAMPLERS["tex_slat"],
            preprocess_image=False, return_latent=True, pipeline_type=f"{args.resolution}_cascade")
        mesh = meshes[0]
        glb = o_voxel.postprocess.to_glb(
            vertices=mesh.vertices, faces=mesh.faces, attr_volume=mesh.attrs, coords=mesh.coords,
            attr_layout=pipeline.pbr_attr_layout, grid_size=res, aabb=[[-0.5, -0.5, -0.5], [0.5, 0.5, 0.5]],
            decimation_target=RAW_FACES, texture_size=RAW_TEXTURE, remesh=True, remesh_band=1,
            remesh_project=0, use_tqdm=False)
        glb.apply_transform(numpy.array(TO_GLTF, dtype=numpy.float64))
        out = model_path(run_dir, image)
        glb.export(out, extension_webp=True)
        manifest["models"][image["stem"]] = {
            "seed": image["seed"], "fov_deg": framing["fov_deg"], "resolution": args.resolution,
            "rembg_model": args.rembg_model, "dinov3_model": args.dinov3_model}
        batches.write_manifest(run_dir, manifest)
        print(f"{PROG}: [{i}/{len(todo)}] {out} ({time.time() - started:.0f} s)")
        torch.cuda.empty_cache()
    print(f"{PROG}: done; fetch {os.path.join(run_dir, batches.MODELS)}/ and run "
          "tools/blender/cleanup_generated.py on it")
    return 0


if __name__ == "__main__":
    sys.exit(main())

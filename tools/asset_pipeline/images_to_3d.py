#!/usr/bin/env python3
"""Image to 3D for the AI asset pipeline (docs/ASSET_PIPELINE.md), with
Pixal3D.

    python3 tools/asset_pipeline/images_to_3d.py asset_batches/hair_01.json [--out DIR] [--dry-run] [--force]

Turns every image of a model kind (kinds.json) still in <out>/<batch>/
(the ones the owner kept after culling) into <out>/<batch>/models_raw/<id>_<n>.glb, a raw, dense, textured
model (40-50 MB), then compresses that with gltf-transform's Draco into
<out>/<batch>/models/<id>_<n>.glb (about 8 MB), for
tools/blender/cleanup_generated.py. Fetch only models/ home. It skips an
image whose compressed model is already there, and compresses a raw model
already there without making it again, unless --force. The pipeline is
loaded once for the whole batch. The images of a texture kind (bark, a leaf
cluster) are not models: it leaves them to cut_out.py and
finish_textures.py.

One image failing (running out of GPU memory, say) does not stop the batch:
the failure is printed, the rest are made, and the run ends by listing the
images that failed, with exit status 1.

It runs on the instance setup_instance.sh prepared: Pixal3D's code in
$PIXAL3D_DIR (default /workspace/Pixal3D), run from its Python environment,
its weights in $PIXAL3D_WEIGHTS (default /workspace/weights/Pixal3D), and
gltf-transform at $GLTF_TRANSFORM (default /workspace/bin/gltf-transform, else
on PATH).

Only permissively licensed weights are used (docs/design/art-direction.md, "AI
pipeline licences"): Pixal3D's pipeline.json names RMBG-2.0 (non-commercial) for
background removal, so this script loads it from a copy of that file,
pipeline_rpg.json, that names the MIT BiRefNet weights instead; and it gives
Pixal3D the framing preset's field of view, so the non-commercial MoGe-2 model
that would estimate one is never loaded.

--dry-run validates the batch and prints the plan: which images, which
settings, which models it would load. --fake runs the batch with a stand-in
for Pixal3D and gltf-transform that writes placeholder files, and fails the
images named with --fake-fail: it tests the batch handling without a GPU.
Both need only the standard library.
"""

import copy
import gc
import json
import math
import os
import shutil
import subprocess
import sys
import time
import traceback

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


# gltf-transform's Draco compression of each raw model (48.5 -> 8.3 MB on
# the first run; Blender imports it as the same mesh, less a few degenerate
# triangles).
DRACO_ARGS = ["--quantize-position", "14", "--quantize-normal", "10", "--quantize-texcoord", "12"]
DEFAULT_GLTF_TRANSFORM = "/workspace/bin/gltf-transform"


def model_path(run_dir, image):
    """The compressed model: what is fetched home and cleaned up."""
    return os.path.join(run_dir, batches.MODELS, image["stem"] + ".glb")


def raw_model_path(run_dir, image):
    """Pixal3D's raw output, which stays on the instance."""
    return os.path.join(run_dir, batches.RAW_MODELS, image["stem"] + ".glb")


def partial(path):
    """Where [path] is written before it is moved into place, so a crash
    never leaves a half-written model that a rerun would take as done."""
    return path[:-len(".glb")] + ".part.glb"


def default_gltf_transform():
    if os.environ.get("GLTF_TRANSFORM"):
        return os.environ["GLTF_TRANSFORM"]
    if os.path.exists(DEFAULT_GLTF_TRANSFORM):
        return DEFAULT_GLTF_TRANSFORM
    return "gltf-transform"


def compress(gltf_transform, raw, out):
    """Draco-compresses [raw] into [out] with gltf-transform."""
    tmp = partial(out)
    result = subprocess.run([gltf_transform, "draco", raw, tmp, *DRACO_ARGS], capture_output=True, text=True)
    if result.returncode != 0 or not os.path.exists(tmp):
        raise RuntimeError(f"gltf-transform draco failed ({result.returncode}): "
                           f"{(result.stderr or result.stdout).strip()[-500:]}")
    os.replace(tmp, out)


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
                     "non-commercial; see docs/design/art-direction.md, \"AI pipeline licences\"")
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


class Pixal3DMaker:
    """Pixal3D, loaded once: make() writes one image's raw model."""

    def __init__(self, args, batch, run_dir):
        import numpy
        import torch
        from PIL import Image

        self.numpy, self.torch, self.Image = numpy, torch, Image
        self.args, self.batch, self.run_dir = args, batch, run_dir
        self.pixal3d, self.pipeline = load_pipeline(args)
        import o_voxel
        self.o_voxel = o_voxel

    def make(self, image, raw):
        torch, args = self.torch, self.args
        framing = self.batch.config.framings[image["asset"]["framing"]]
        prepared = self.pipeline.preprocess_image(self.Image.open(os.path.join(self.run_dir, image["stem"] + ".png")))
        torch.manual_seed(image["seed"])
        meshes, (_shape, _tex, res) = self.pipeline.run(
            prepared, camera_params=camera(self.pixal3d, torch, framing["fov_deg"]), seed=image["seed"],
            sparse_structure_sampler_params=SAMPLERS["sparse_structure"],
            shape_slat_sampler_params=SAMPLERS["shape_slat"], tex_slat_sampler_params=SAMPLERS["tex_slat"],
            preprocess_image=False, return_latent=True, pipeline_type=f"{args.resolution}_cascade")
        mesh = meshes[0]
        glb = self.o_voxel.postprocess.to_glb(
            vertices=mesh.vertices, faces=mesh.faces, attr_volume=mesh.attrs, coords=mesh.coords,
            attr_layout=self.pipeline.pbr_attr_layout, grid_size=res, aabb=[[-0.5, -0.5, -0.5], [0.5, 0.5, 0.5]],
            decimation_target=RAW_FACES, texture_size=RAW_TEXTURE, remesh=True, remesh_band=1,
            remesh_project=0, use_tqdm=False)
        glb.apply_transform(self.numpy.array(TO_GLTF, dtype=self.numpy.float64))
        tmp = partial(raw)
        glb.export(tmp, extension_webp=True)
        os.replace(tmp, raw)

    def compress(self, raw, out):
        compress(self.args.gltf_transform, raw, out)

    def release(self):
        """Frees what a failed (or finished) image left on the GPU."""
        gc.collect()
        self.torch.cuda.empty_cache()


class FakeMaker:
    """--fake: placeholder files for Pixal3D and gltf-transform, and a
    failure for each image named with --fake-fail."""

    def __init__(self, fail):
        self.fail = set(fail)

    def make(self, image, raw):
        if image["stem"] in self.fail:
            raise RuntimeError("fake failure (--fake-fail)")
        with open(raw, "w") as f:
            f.write(f"fake raw model of {image['stem']}\n")

    def compress(self, raw, out):
        shutil.copyfile(raw, out)

    def release(self):
        pass


def main():
    parser = batches.parser(__doc__.splitlines()[0])
    parser.add_argument("--force", action="store_true", help="remake models that are already there")
    parser.add_argument("--pixal3d-dir", default=os.environ.get("PIXAL3D_DIR", "/workspace/Pixal3D"),
                        help="Pixal3D's code (default: $PIXAL3D_DIR or /workspace/Pixal3D)")
    parser.add_argument("--weights", default=os.environ.get("PIXAL3D_WEIGHTS", "/workspace/weights/Pixal3D"),
                        help="Pixal3D's weights (default: $PIXAL3D_WEIGHTS or /workspace/weights/Pixal3D)")
    parser.add_argument("--gltf-transform", default=default_gltf_transform(),
                        help=f"gltf-transform, which compresses the models (default: $GLTF_TRANSFORM, else "
                             f"{DEFAULT_GLTF_TRANSFORM} if it is there, else on PATH)")
    parser.add_argument("--dinov3-model", default=DINOV3_MODEL, help=f"default {DINOV3_MODEL}")
    parser.add_argument("--rembg-model", default=REMBG_MODEL, help=f"default {REMBG_MODEL}")
    parser.add_argument("--resolution", type=int, choices=(1024, 1536), default=1536,
                        help="Pixal3D's cascade resolution (default 1536)")
    parser.add_argument("--low-vram", action="store_true",
                        help="Pixal3D's low-VRAM mode: about 10-12 GB instead of about 18, slower")
    parser.add_argument("--fake", action="store_true",
                        help="for tests: write placeholder models instead of running Pixal3D and gltf-transform")
    parser.add_argument("--fake-fail", action="append", default=[], metavar="ID_N",
                        help="with --fake: make this image fail (repeatable)")
    args = parser.parse_args()
    if args.fake_fail and not args.fake:
        parser.error("--fake-fail needs --fake")
    for name in (args.dinov3_model, args.rembg_model):
        if any(refused in name.lower() for refused in REFUSED):
            sys.exit(f"{PROG}: {name}: its licence is non-commercial; see "
                     "docs/design/art-direction.md, \"AI pipeline licences\"")

    batch = batches.load_or_exit(PROG, args.batch)
    run_dir = batch.run_dir(args.out)
    kept = batches.kept_images(batch, run_dir, "model")
    textures = batches.kept_images(batch, run_dir, "texture")
    todo = [image for image in kept if args.force or not os.path.exists(model_path(run_dir, image))]
    print(f"{PROG}: {batches.summary(batch)}")
    if batch.images("texture"):
        print(f"{PROG}: {len(batch.images('texture'))} images are of texture kinds, not models "
              f"({len(textures)} kept): cut_out.py and finish_textures.py make those")
    print(f"{PROG}: {len(kept)} images kept in {run_dir}/; {len(todo)} to turn into models, "
          f"{len(kept) - len(todo)} already done")
    if args.fake:
        print(f"{PROG}: fake run: placeholder models, no Pixal3D, no gltf-transform")
    else:
        print(f"{PROG}: Pixal3D at {args.resolution}{' (low VRAM)' if args.low_vram else ''}; "
              f"background removal {args.rembg_model}; image features {args.dinov3_model}; "
              "field of view from the framing preset, so MoGe-2 is never loaded")
        print(f"{PROG}: raw models in {batches.RAW_MODELS}/, compressed into {batches.MODELS}/ with "
              f"{args.gltf_transform} draco {' '.join(DRACO_ARGS)}")
    if args.dry_run:
        if not kept and batch.images("model"):
            print(f"{PROG}: no images in {run_dir}/ yet: run generate_images.py and cull first")
        for image in todo:
            framing = batch.config.framings[image["asset"]["framing"]]
            print(f"  {image['stem']}.png -> {os.path.relpath(model_path(run_dir, image), run_dir)}  "
                  f"seed {image['seed']}, field of view {framing['fov_deg']} deg")
        print(f"{PROG}: dry run; nothing loaded or written")
        return 0
    if not todo:
        return 0

    if args.fake:
        maker = FakeMaker(args.fake_fail)
    else:
        for path in (args.pixal3d_dir, os.path.join(args.weights, "pipeline.json")):
            if not os.path.exists(path):
                sys.exit(f"{PROG}: {path} is missing; run tools/asset_pipeline/setup_instance.sh first")
        if not shutil.which(args.gltf_transform):
            sys.exit(f"{PROG}: no gltf-transform at {args.gltf_transform}; run "
                     "tools/asset_pipeline/setup_instance.sh first, or pass --gltf-transform")
        maker = Pixal3DMaker(args, batch, run_dir)

    batches.ensure_dir(os.path.join(run_dir, batches.MODELS))
    batches.ensure_dir(os.path.join(run_dir, batches.RAW_MODELS))
    manifest = batches.read_manifest(run_dir)
    manifest.setdefault("models", {})
    started = time.time()
    failed = []
    for i, image in enumerate(todo, 1):
        framing = batch.config.framings[image["asset"]["framing"]]
        raw, out = raw_model_path(run_dir, image), model_path(run_dir, image)
        error = None
        try:
            if args.force or not os.path.exists(raw):
                maker.make(image, raw)
            maker.compress(raw, out)
        except Exception as e:  # noqa: BLE001 - one image's failure must not stop the batch
            # Only text is kept: the traceback's frames hold GPU memory.
            error = (f"{type(e).__name__}: {e}".splitlines() or [type(e).__name__])[0], traceback.format_exc()
        if error:
            failed.append((image["stem"], error[0]))
            print(f"{PROG}: [{i}/{len(todo)}] {image['stem']} FAILED ({time.time() - started:.0f} s); "
                  f"going on with the rest:\n{error[1]}", file=sys.stderr)
            maker.release()
            continue
        manifest["models"][image["stem"]] = {
            "seed": image["seed"], "fov_deg": framing["fov_deg"],
            "resolution": "fake" if args.fake else args.resolution, "low_vram": args.low_vram,
            "rembg_model": args.rembg_model, "dinov3_model": args.dinov3_model,
            "raw_bytes": os.path.getsize(raw), "bytes": os.path.getsize(out),
            "compression": ["draco", *DRACO_ARGS]}
        batches.write_manifest(run_dir, manifest)
        print(f"{PROG}: [{i}/{len(todo)}] {out} ({os.path.getsize(raw) / 1e6:.1f} -> "
              f"{os.path.getsize(out) / 1e6:.1f} MB; {time.time() - started:.0f} s)")
        maker.release()
    made = len(todo) - len(failed)
    print(f"{PROG}: {made} of {len(todo)} made; fetch {os.path.join(run_dir, batches.MODELS)}/ and run "
          "tools/blender/cleanup_generated.py on it")
    if failed:
        print(f"{PROG}: {len(failed)} failed (rerun to retry only these, e.g. with --low-vram or "
              "--resolution 1024):", file=sys.stderr)
        for stem, reason in failed:
            print(f"  {stem}: {reason}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Text to image for the AI asset pipeline (docs/ASSET_PIPELINE.md), with
Z-Image Turbo.

    python3 tools/asset_pipeline/generate_images.py asset_batches/<batch>.json [--out DIR] [--dry-run] [--force]

Writes each variant of each asset in the batch as <out>/<batch>/<id>_<n>.png
and records it in <out>/<batch>/manifest.json: its prompt, seed, size and
settings. A rerun skips every image the manifest already has with the same
prompt, seed and settings, whether its file is still there or the culling
took it away (cull.py), so a culled image never comes back; --force makes
every image again.

--dry-run validates the batch and prints every prompt and file it would
make. It needs only the standard library: no GPU, no torch. A batch that
names a retired kind or framing (batch.py) is refused, dry run or not:
nothing new is made of one (#232).

The model is the diffusers ZImagePipeline from Tongyi-MAI/Z-Image-Turbo
(Apache-2.0; docs/design/art-direction.md, "AI pipeline licences"), pinned to a
revision. Turbo takes 9 steps and no guidance (its model card).
"""

import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import batch as batches  # noqa: E402

PROG = "generate_images.py"
MODEL = "Tongyi-MAI/Z-Image-Turbo"
# The model revision the pipeline was written against (2026-12-13).
REVISION = "f332072aa78be7aecdf3ee76d5c247082da564a6"
STEPS = 9
GUIDANCE = 0.0


def settings_for(batch, image):
    preset = batch.config.framings[image["asset"]["framing"]]
    return {"model": MODEL, "revision": REVISION, "steps": STEPS, "guidance": GUIDANCE,
            "width": preset["width"], "height": preset["height"]}


def makes(batch, asset):
    """What the asset's images become, in words."""
    kind = batch.config.kinds[asset["kind"]]
    if kind["makes"] == "model":
        return "a model, with images_to_3d.py"
    finish = {"tile": "tiled", "cut_out": "cut out"}[kind["finish"]]
    return f"a texture, {finish}, with finish_textures.py; not a model"


def plan(batch, run_dir, force):
    """(image, settings, reason) for every image a run makes, and the
    number it skips."""
    manifest = batches.read_manifest(run_dir)
    todo, skipped = [], 0
    for image in batch.images():
        settings = settings_for(batch, image)
        known = manifest["images"].get(image["stem"])
        if force:
            todo.append((image, settings, "forced"))
        elif known is None:
            todo.append((image, settings, "new"))
        elif known.get("fingerprint") != batches.fingerprint(image, settings):
            todo.append((image, settings, "changed"))
        else:
            skipped += 1
    return todo, skipped


def main():
    parser = batches.parser(__doc__.splitlines()[0])
    parser.add_argument("--force", action="store_true", help="make every image again")
    args = parser.parse_args()
    batch = batches.load_or_exit(PROG, args.batch, allow_retired=False)
    run_dir = batch.run_dir(args.out)
    todo, skipped = plan(batch, run_dir, args.force)

    print(f"{PROG}: {batches.summary(batch)}")
    print(f"{PROG}: writes to {run_dir}/; {len(todo)} to make, {skipped} already made (or culled)")
    if args.dry_run:
        last = None
        for image, settings, reason in todo:
            if image["asset"]["id"] != last:
                last = image["asset"]["id"]
                print(f"\n{last} ({image['asset']['kind']}, {settings['width']}x{settings['height']}; "
                      f"{makes(batch, image['asset'])}):")
                print(f"  prompt: {image['prompt']}")
            print(f"  {image['stem']}.png  seed {image['seed']}  ({reason})")
        print(f"\n{PROG}: dry run; nothing written")
        return 0
    if not todo:
        return 0

    import torch
    from diffusers import ZImagePipeline

    batches.ensure_dir(run_dir)
    print(f"{PROG}: loading {MODEL}@{REVISION[:7]}")
    pipe = ZImagePipeline.from_pretrained(MODEL, revision=REVISION, torch_dtype=torch.bfloat16,
                                          low_cpu_mem_usage=False)
    pipe.to("cuda")
    manifest = batches.read_manifest(run_dir)
    manifest["batch"] = batch.name
    started = time.time()
    for i, (image, settings, _reason) in enumerate(todo, 1):
        generator = torch.Generator("cuda").manual_seed(image["seed"])
        result = pipe(prompt=image["prompt"], width=settings["width"], height=settings["height"],
                      num_inference_steps=settings["steps"], guidance_scale=settings["guidance"],
                      generator=generator).images[0]
        path = os.path.join(run_dir, image["stem"] + ".png")
        result.save(path)
        manifest["images"][image["stem"]] = {
            "asset": image["asset"]["id"], "kind": image["asset"]["kind"], "variant": image["variant"],
            "seed": image["seed"], "prompt": image["prompt"], "framing": image["asset"]["framing"],
            "fingerprint": batches.fingerprint(image, settings), **settings,
        }
        batches.write_manifest(run_dir, manifest)
        print(f"{PROG}: [{i}/{len(todo)}] {path} ({time.time() - started:.0f} s)")
    print(f"{PROG}: done; review {run_dir} with contact_sheet.py")
    return 0


if __name__ == "__main__":
    sys.exit(main())

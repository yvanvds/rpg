#!/usr/bin/env python3
"""Background removal for the cut-out texture kinds of the AI asset
pipeline (docs/ASSET_PIPELINE.md, "Tree textures"), with BiRefNet.

    python3 tools/asset_pipeline/cut_out.py asset_batches/trees_01.json [--out DIR] [--dry-run] [--force] [--method key]

For every image of a kind whose finish is cut_out (kinds.json: a leaf
cluster) still in <out>/<batch>/ (the ones the owner kept after culling), it
writes the subject's matte, <out>/<batch>/mattes/<id>_<n>.png: a greyscale
PNG of the image's size, white where the subject is, black where the
background is, soft at the edges. finish_textures.py, on your own machine,
cuts the texture out with it. It skips an image whose matte is already
there, unless --force, and records each matte in <out>/<batch>/manifest.json.

--method birefnet (the default) runs BiRefNet (MIT; the weights
setup_instance.sh downloads, which images_to_3d.py also uses), on the GPU
instance, from its Python environment. --method key needs no GPU and no
torch, only Pillow and NumPy: it keys out the background's colour, taken
from the image's border, which works only on a plain, even background. Use
it to try the step on your own machine, and in the tests.

--dry-run validates the batch and prints the plan, with the standard
library only.
"""

import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import batch as batches  # noqa: E402

PROG = "cut_out.py"
METHODS = ("birefnet", "key")
# The original BiRefNet weights (MIT), pinned as setup_instance.sh pins them.
BIREFNET = "ZhengPeng7/BiRefNet"
BIREFNET_REVISION = "e2bf8e4460fc8fa32bba5ea4d94b3233d367b0e4"
# BiRefNet's input: its training resolution and ImageNet's normalisation.
BIREFNET_SIZE = 1024
MEAN = (0.485, 0.456, 0.406)
STD = (0.229, 0.224, 0.225)
# The key: the background's colour is the median of a border this wide (a
# share of the image's side); a pixel this far from it in RGB (0-255) is
# background up to KEY_LOW and subject from KEY_HIGH, soft between.
KEY_BORDER = 0.02
KEY_LOW = 18.0
KEY_HIGH = 48.0


def matte_path(run_dir, image):
    return os.path.join(run_dir, batches.MATTES, image["stem"] + ".png")


def cut_out_images(batch, run_dir):
    """The kept images of the cut-out kinds, in batch order."""
    return [image for image in batches.kept_images(batch, run_dir, "texture")
            if batch.config.kinds[image["asset"]["kind"]]["finish"] == "cut_out"]


def key_matte(rgb):
    """The matte of [rgb] (an H x W x 3 uint8 array) against the colour of
    its border: a float array, 1 on the subject."""
    import numpy

    h, w, _ = rgb.shape
    band = max(1, round(min(h, w) * KEY_BORDER))
    border = numpy.concatenate([rgb[:band].reshape(-1, 3), rgb[-band:].reshape(-1, 3),
                                rgb[:, :band].reshape(-1, 3), rgb[:, -band:].reshape(-1, 3)])
    background = numpy.median(border.astype(numpy.float32), axis=0)
    distance = numpy.linalg.norm(rgb.astype(numpy.float32) - background, axis=2)
    t = numpy.clip((distance - KEY_LOW) / (KEY_HIGH - KEY_LOW), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


class KeyMatter:
    name = "key"

    def matte(self, path):
        import numpy
        from PIL import Image

        rgb = numpy.asarray(Image.open(path).convert("RGB"))
        return Image.fromarray(numpy.round(key_matte(rgb) * 255).astype(numpy.uint8), "L")


class BiRefNetMatter:
    """BiRefNet, loaded once."""

    name = "birefnet"

    def __init__(self):
        import numpy
        import torch
        from PIL import Image
        from transformers import AutoModelForImageSegmentation

        self.numpy, self.torch, self.Image = numpy, torch, Image
        print(f"{PROG}: loading {BIREFNET}@{BIREFNET_REVISION[:7]}")
        self.model = AutoModelForImageSegmentation.from_pretrained(BIREFNET, revision=BIREFNET_REVISION,
                                                                   trust_remote_code=True)
        self.model.to("cuda").eval()

    def matte(self, path):
        numpy, torch, Image = self.numpy, self.torch, self.Image
        image = Image.open(path).convert("RGB")
        resized = image.resize((BIREFNET_SIZE, BIREFNET_SIZE), Image.BILINEAR)
        array = (numpy.asarray(resized, dtype=numpy.float32) / 255.0 - MEAN) / STD
        tensor = torch.from_numpy(array.transpose(2, 0, 1).astype(numpy.float32)).unsqueeze(0).to("cuda")
        with torch.no_grad():
            prediction = self.model(tensor)[-1].sigmoid()[0, 0].float().cpu().numpy()
        matte = Image.fromarray(numpy.round(prediction * 255).astype(numpy.uint8), "L")
        return matte.resize(image.size, Image.BILINEAR)


def main():
    parser = batches.parser(__doc__.splitlines()[0])
    parser.add_argument("--force", action="store_true", help="make mattes that are already there again")
    parser.add_argument("--method", choices=METHODS, default="birefnet",
                        help="birefnet (default; on the GPU instance) or key (a plain background's colour; "
                             "Pillow and NumPy only)")
    args = parser.parse_args()
    batch = batches.load_or_exit(PROG, args.batch)
    run_dir = batch.run_dir(args.out)
    kept = cut_out_images(batch, run_dir)
    todo = [image for image in kept if args.force or not os.path.exists(matte_path(run_dir, image))]
    print(f"{PROG}: {batches.summary(batch)}")
    print(f"{PROG}: {len(kept)} cut-out images kept in {run_dir}/; {len(todo)} to matte with {args.method}, "
          f"{len(kept) - len(todo)} already done")
    if args.dry_run:
        for image in todo:
            print(f"  {image['stem']}.png -> {os.path.relpath(matte_path(run_dir, image), run_dir)}")
        print(f"{PROG}: dry run; nothing loaded or written")
        return 0
    if not todo:
        return 0

    matter = BiRefNetMatter() if args.method == "birefnet" else KeyMatter()
    batches.ensure_dir(os.path.join(run_dir, batches.MATTES))
    manifest = batches.read_manifest(run_dir)
    manifest.setdefault("mattes", {})
    started = time.time()
    for i, image in enumerate(todo, 1):
        out = matte_path(run_dir, image)
        tmp = out[:-len(".png")] + ".part.png"
        matter.matte(os.path.join(run_dir, image["stem"] + ".png")).save(tmp, format="PNG")
        os.replace(tmp, out)
        manifest["mattes"][image["stem"]] = (
            {"method": "birefnet", "model": BIREFNET, "revision": BIREFNET_REVISION}
            if matter.name == "birefnet" else {"method": "key"})
        batches.write_manifest(run_dir, manifest)
        print(f"{PROG}: [{i}/{len(todo)}] {out} ({time.time() - started:.0f} s)")
    print(f"{PROG}: done; fetch {os.path.join(run_dir, batches.MATTES)}/ home and run finish_textures.py")
    return 0


if __name__ == "__main__":
    sys.exit(main())

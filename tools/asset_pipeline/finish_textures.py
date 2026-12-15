#!/usr/bin/env python3
"""Kept image to game texture for the texture kinds of the AI asset
pipeline (docs/ASSET_PIPELINE.md, "Tree textures"): the bark and the leaf
clusters of the procedural trees.

    python3 tools/asset_pipeline/finish_textures.py asset_batches/trees_01.json [--out DIR] [--dest DIR] [--matte key] [--only ID_N]... [--all] [--force] [--dry-run]

For every image of a texture kind (kinds.json) still in <out>/<batch>/ (the
ones the owner kept after culling), it writes <dest>/<id>_<n>.png, by
default in assets/generated/<batch>/, as its kind's finish says:

- tile (bark): scaled to texture_size, then made seamless both ways: the
  image is blended with itself turned half a tile round, across, then up,
  over a band of tile_blend of its side at each edge, so its edges meet
  their opposites and the middle stays as painted.
- cut_out (a leaf cluster): the background removed with its matte,
  <out>/<batch>/mattes/<id>_<n>.png (cut_out.py, on the GPU instance; or
  --matte key, to key out a plain background here), then trimmed to the
  subject (alpha 0.5 and up, as the foliage shader cuts it) with margin_px
  of empty space at the top and sides, widened so the stem (the middle of
  the subject's bottom rows) is at the centre of the bottom edge, and
  scaled so its longer side is texture_size. The card's shape comes from
  this aspect (tools/generate_trees.gd).

Each texture gets an .import file with mipmaps (and, for a cut-out, mipmaps
that keep their alpha-test coverage), as tools/generate_tree_textures.gd
gives its stand-ins, so run `godot --headless --import` afterwards.

With the default --dest, each texture is an asset in
tools/asset_manifest.json, listed as a draft with its provenance (the
batch, id, variant and the kept image's sha256, and the matte's method), as
cleanup_generated.py lists models; --only, --all and --force work as in
every asset tool. With another --dest (or --manifest), no manifest is
touched unless --manifest names one.

Needs Pillow and NumPy; --dry-run needs only the standard library.
"""

import hashlib
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "blender"))
import asset_manifest  # noqa: E402
import batch as batches  # noqa: E402

PROG = "finish_textures.py"
GENERATED = os.path.join(batches.REPO, "assets", "generated")
# The alpha_cutoff of scenes/world/painterly_foliage.gdshader.
ALPHA_CUTOFF = 0.5
# The stem is the middle of the subject's bottom rows: this share of its
# height.
STEM_ROWS = 0.04
# A cut-out's sides are rounded up to a multiple of this (block
# compression works in 4 x 4 blocks).
BLOCK = 4


def parse_args():
    parser = batches.parser(__doc__.splitlines()[0])
    parser.add_argument("--dest", help="where the textures go (default assets/generated/<batch>)")
    parser.add_argument("--manifest", help="the asset manifest to read and write (default tools/asset_manifest.json, "
                                           "and only when --dest is the default)")
    parser.add_argument("--matte", choices=("cut_out", "key"), default="cut_out",
                        help="cut_out (default): the mattes cut_out.py made; key: key out a plain background here")
    asset_manifest.add_arguments(parser)
    return parser.parse_args()


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


# --- The finishes ---------------------------------------------------------------------


def smoothstep(t):
    return t * t * (3.0 - 2.0 * t)


def edge_weights(n, band):
    """For each of [n] pixels along an axis, how much of the image itself
    it keeps (1) over the image turned half a tile round (0): 0 at both
    edges, rising smoothly to 1 over [band] pixels."""
    import numpy

    distance = numpy.minimum(numpy.arange(n) + 0.5, n - numpy.arange(n) - 0.5)
    return smoothstep(numpy.clip(distance / max(band, 1.0), 0.0, 1.0))


def tile(rgb, blend):
    """[rgb] (H x W x 3, float) made seamless both ways: blended across with
    itself turned half a tile round across, then the same up. Each pass
    keeps the other's seamlessness, as its weights don't change along the
    other axis."""
    import numpy

    h, w, _ = rgb.shape
    across = edge_weights(w, blend * w)[None, :, None]
    rgb = rgb * across + numpy.roll(rgb, w // 2, axis=1) * (1.0 - across)
    up = edge_weights(h, blend * h)[:, None, None]
    return rgb * up + numpy.roll(rgb, h // 2, axis=0) * (1.0 - up)


def finish_tile(kind, image_path):
    import numpy
    from PIL import Image

    size = kind["texture_size"]
    image = Image.open(image_path).convert("RGB").resize((size, size), Image.LANCZOS)
    rgb = tile(numpy.asarray(image, dtype=numpy.float32), kind.get("tile_blend", 0.25))
    return Image.fromarray(numpy.clip(numpy.round(rgb), 0, 255).astype(numpy.uint8), "RGB"), []


def subject_box(alpha):
    """(top, bottom, left, right, stem_x) of the subject in [alpha] (float,
    0-1): its extent at the shader's cutoff (bottom and right exclusive),
    and the middle of its bottom rows; None when there is none."""
    import numpy

    solid = alpha >= ALPHA_CUTOFF
    rows = numpy.flatnonzero(solid.any(axis=1))
    cols = numpy.flatnonzero(solid.any(axis=0))
    if rows.size == 0:
        return None
    top, bottom = int(rows[0]), int(rows[-1]) + 1
    left, right = int(cols[0]), int(cols[-1]) + 1
    stem_rows = solid[max(top, bottom - max(1, round((bottom - top) * STEM_ROWS))):bottom]
    stem_x = float(numpy.flatnonzero(stem_rows.any(axis=0)).mean()) + 0.5
    return top, bottom, left, right, stem_x


def finish_cut_out(kind, image_path, matte):
    """The cut-out texture of the image at [image_path] with [matte] (a
    PIL greyscale image, or None to key the background here), and any
    warnings."""
    import numpy
    from PIL import Image

    import cut_out

    image = Image.open(image_path).convert("RGB")
    rgb = numpy.asarray(image)
    if matte is None:
        alpha = cut_out.key_matte(rgb)
    else:
        alpha = numpy.asarray(matte.convert("L").resize(image.size, Image.BILINEAR), dtype=numpy.float32) / 255.0
    box = subject_box(alpha)
    if box is None:
        raise ValueError("the matte holds no subject (nothing at alpha 0.5 or more)")
    top, bottom, left, right, stem_x = box
    h, w = alpha.shape
    warnings = [f"the subject touches the image's {side} edge, so it may be cut off"
                for side, touches in (("top", top == 0), ("left", left == 0), ("right", right == w)) if touches]
    margin = kind.get("margin_px", 4)
    half = max(stem_x - left, right - stem_x)
    crop_left = round(stem_x - half) - margin
    crop_right = round(stem_x + half) + margin
    crop_top = top - margin
    rgba = numpy.dstack([rgb, numpy.round(alpha * 255).astype(numpy.uint8)])
    # The crop can reach past the image (the stem off-centre, the margin):
    # pad with transparent pixels.
    pad = max(0, -crop_left, crop_right - w, -crop_top)
    rgba = numpy.pad(rgba, ((pad, pad), (pad, pad), (0, 0)))
    crop = rgba[crop_top + pad:bottom + pad, crop_left + pad:crop_right + pad]
    out = Image.fromarray(crop, "RGBA")
    size = kind["texture_size"]
    scale = size / max(out.size)
    width = max(BLOCK, -(-round(out.size[0] * scale) // BLOCK) * BLOCK)
    height = max(BLOCK, -(-round(out.size[1] * scale) // BLOCK) * BLOCK)
    # The aspect survives the rounding up to whole blocks within a pixel or
    # two; the stem stays on the bottom edge, at the centre.
    return out.resize((width, height), Image.LANCZOS), warnings


# --- Import settings --------------------------------------------------------------------


def import_params(cut):
    """The .import [params] a texture needs: mipmaps, and for a cut-out
    ones that keep the share of texels above the foliage shader's cutoff."""
    return {"mipmaps/generate": "true", "mipmaps/preserve_alpha_test_coverage": "true" if cut else "false",
            "mipmaps/alpha_test_threshold": f"{ALPHA_CUTOFF}"}


def write_import(path, cut):
    """Sets import_params() in [path]'s .import file, made if missing, as
    tools/generate_tree_textures.gd does; Godot fills in the rest when it
    imports the texture."""
    params = import_params(cut)
    target = path + ".import"
    if not os.path.exists(target):
        lines = ["[remap]", "", 'importer="texture"', 'type="CompressedTexture2D"', "", "[params]", ""]
        lines += [f"{key}={value}" for key, value in params.items()]
        with open(target, "w") as f:
            f.write("\n".join(lines) + "\n")
        return
    with open(target) as f:
        lines = f.read().splitlines()
    kept = [line for line in lines if line.split("=", 1)[0] not in params]
    if "[params]" not in kept:
        kept += ["", "[params]", ""]
    at = kept.index("[params]") + 1
    if at < len(kept) and kept[at] == "":
        at += 1
    kept[at:at] = [f"{key}={value}" for key, value in params.items()]
    with open(target, "w") as f:
        f.write("\n".join(kept) + "\n")


# --- The run ------------------------------------------------------------------------------


def describe(batch, image, run_dir, matte_method):
    kind = batch.config.kinds[image["asset"]["kind"]]
    if kind["finish"] == "tile":
        return f"tiled, {kind['texture_size']} px square"
    if matte_method == "key":
        how = "the background keyed out here"
    else:
        matte = os.path.join(run_dir, batches.MATTES, image["stem"] + ".png")
        how = f"cut out with {os.path.relpath(matte, run_dir)}" + (
            "" if os.path.exists(matte) else " (missing: run cut_out.py on the instance and fetch mattes/)")
    return f"{how}, trimmed, the stem at the bottom centre, {kind['texture_size']} px on its longer side"


def main():
    args = parse_args()
    batch = batches.load_or_exit(PROG, args.batch)
    run_dir = batch.run_dir(args.out)
    default_dest = os.path.join(GENERATED, batch.name)
    dest = os.path.abspath(args.dest or default_dest)
    kept = {image["stem"]: image for image in batches.kept_images(batch, run_dir, "texture")}
    print(f"{PROG}: {batches.summary(batch)}")
    print(f"{PROG}: {len(batch.images('texture'))} images of texture kinds, {len(kept)} kept in {run_dir}/; "
          f"{len(batch.images('model'))} of model kinds are images_to_3d.py's")
    files = {stem: os.path.join(dest, stem + ".png") for stem in kept}
    manifest = None
    if dest == default_dest or args.manifest:
        manifest = asset_manifest.Manifest(args.manifest or asset_manifest.PATH)
        owned = {stem: [asset_manifest.res_path(path)] for stem, path in files.items()}
        if not owned and args.only:
            sys.exit(f"{PROG}: no kept image for {', '.join(args.only)} in {run_dir}")
        build = manifest.select(PROG, owned, args) if owned else []
    else:
        unknown = [stem for stem in args.only if stem not in kept]
        if unknown:
            sys.exit(f"{PROG}: no kept image for {', '.join(unknown)} in {run_dir}")
        build = [stem for stem in kept if stem in args.only or not args.only]
    for stem in build:
        image = kept[stem]
        print(f"  {stem}.png ({image['asset']['kind']}, a texture, not a model): "
              f"{describe(batch, image, run_dir, args.matte)} -> {files[stem]}")
    if args.dry_run:
        if not kept and batch.images("texture"):
            print(f"{PROG}: no images in {run_dir}/ yet: run generate_images.py and cull first")
        print(f"{PROG}: dry run; nothing written")
        return 0

    from PIL import Image

    failed = []
    for stem in build:
        image = kept[stem]
        kind = batch.config.kinds[image["asset"]["kind"]]
        source = os.path.join(run_dir, stem + ".png")
        details = {"batch": batch.name, "id": image["asset"]["id"], "variant": image["variant"],
                   "image_sha256": sha256(source)}
        try:
            if kind["finish"] == "tile":
                texture, warnings = finish_tile(kind, source)
            else:
                matte = None
                if args.matte == "cut_out":
                    matte_file = os.path.join(run_dir, batches.MATTES, stem + ".png")
                    if not os.path.exists(matte_file):
                        raise FileNotFoundError(f"no matte {matte_file}: run cut_out.py on the instance and "
                                                "fetch mattes/ (or pass --matte key)")
                    matte = Image.open(matte_file)
                    method = batches.read_manifest(run_dir).get("mattes", {}).get(stem, {}).get("method", "unknown")
                else:
                    method = "key"
                details["matte"] = method
                texture, warnings = finish_cut_out(kind, source, matte)
        except (OSError, ValueError) as e:
            failed.append((stem, str(e)))
            print(f"{PROG}: {stem} FAILED: {e}", file=sys.stderr)
            continue
        os.makedirs(dest, exist_ok=True)
        path = files[stem]
        texture.save(path, format="PNG")
        write_import(path, kind["finish"] == "cut_out")
        print(f"{PROG}: wrote {path} ({texture.size[0]} x {texture.size[1]})")
        for warning in warnings:
            print(f"  warning: {warning}")
        if manifest is not None:
            manifest.record([asset_manifest.res_path(path)], asset_manifest.tool_path(__file__), details)
    print(f"{PROG}: {len(build) - len(failed)} of {len(build)} made; run godot --headless --import")
    if failed:
        for stem, reason in failed:
            print(f"  {stem}: {reason}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

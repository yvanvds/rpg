# AI asset pipeline

The runbook for making a batch of assets with the AI asset pipeline
([Design: Art direction](DESIGN.md#art-direction), #42). One batch is one
session on a rented GPU:

1. Claude writes a **prompt batch**, `asset_batches/<batch>.json`.
2. **Text to image**: `generate_images.py` makes every variant with
   Z-Image Turbo.
3. **Culling**: the owner looks at the contact sheet and deletes the bad
   images.
4. **Image to 3D**: `images_to_3d.py` turns the kept images into raw models
   with Pixal3D.
5. **Cleanup**: `tools/blender/cleanup_generated.py`, on your own machine,
   turns the raw models into game assets in `assets/generated/<batch>/`.

Steps 2 to 4 run on the rented GPU; 1 and 5 do not need one. Rigging
creatures (UniRig) is a later issue.

The models' licences, and why the pipeline never loads RMBG-2.0 or MoGe-2,
are in [Design: AI pipeline licences](DESIGN.md#ai-pipeline-licences).

## The files

| File | What it is |
| --- | --- |
| `asset_batches/<batch>.json` | A prompt batch. Committed. |
| `tools/asset_pipeline/styles.json` | Style blocks (the painterly look, in our own words), framing presets (view, lighting, background, image size, and the view's turn and field of view) and the forbidden terms. |
| `tools/asset_pipeline/kinds.json` | Per kind of asset: the triangle budget, the LOD ratios, the texture size, the default size in metres and where the origin goes. |
| `tools/asset_pipeline/batch.py` | The batch format and its validation, shared by every script. |
| `tools/asset_pipeline/generate_images.py` | Text to image (Z-Image Turbo). |
| `tools/asset_pipeline/contact_sheet.py` | The contact sheet for culling. |
| `tools/asset_pipeline/images_to_3d.py` | Image to 3D (Pixal3D). |
| `tools/asset_pipeline/setup_instance.sh` | Prepares a fresh GPU instance. |
| `tools/blender/cleanup_generated.py` | Raw model to game asset (Blender). |
| `tools/blender/sample_dense_glb.py` | A dense stand-in raw model, to try the cleanup without a GPU run. |
| `asset_runs/<batch>/` | The raw outputs: `<id>_<n>.png`, `manifest.json`, `contact_sheet.html`, `models/<id>_<n>.glb`. **Never committed** (git and Godot ignore `asset_runs/`). |
| `assets/generated/<batch>/` | The cleaned assets, one `.glb` per kept model. Committed, as drafts in `tools/asset_manifest.json`, with one `CREDITS.md` row per batch. |

Every script takes `--dry-run`: it validates the batch and prints its plan,
without a GPU and without writing anything. Run them on a new batch before
renting anything:

```sh
python3 tools/asset_pipeline/generate_images.py asset_batches/hair_01.json --dry-run
python3 tools/asset_pipeline/contact_sheet.py asset_batches/hair_01.json --dry-run
python3 tools/asset_pipeline/images_to_3d.py asset_batches/hair_01.json --dry-run
python3 tools/blender/cleanup_generated.py --batch asset_batches/hair_01.json --dry-run
tools/asset_pipeline/setup_instance.sh --dry-run
```

`tests/test_asset_pipeline.gd` runs these in the GUT suite, on `hair_01` and
on a broken fixture batch, which every script must reject.

## Writing a batch

The format is documented at the top of `tools/asset_pipeline/batch.py`. Each
asset has an `id`, a `kind`, a `prompt`, a `style` block, a `framing`
preset, a number of `variants` and a `seed` (variant *n* uses seed + *n* −
1), and optionally `size_m` (the longest side of the finished model, in
metres) and a `note`. The batch's `batch` is its file name.

- The **prompt** describes only the subject, in plain words. The framing
  preset wraps it in the view, lighting and background, and the style block
  adds the look; the full prompt is printed by `generate_images.py
  --dry-run`.
- Never name a game, studio or artist, and never write "in the style of":
  the scripts reject a prompt (or style block) with a term from
  `forbidden_terms` in `styles.json`. Describe the look instead.
- Framings are for image-to-3D: one whole object, centred, flat
  shadowless light, a plain light grey background, a long lens. A framing
  says which kinds it is for.
- Four variants per asset is a good start: culling keeps the best one or
  two.

### The hair_01 framing

`hair_01` (for #43) is 20 hairstyles and 10 beards, all with the framing
`hair_on_mannequin_3q`: the hair (or beard) **on a bald, featureless
mannequin bust** (head, neck and shoulders, matte pale blue-grey), turned
35° in a three-quarter view. Why:

- **Image-to-3D needs a solid object.** Hair on its own is a thin, hollow
  shell; from one image Pixal3D would have to guess the head inside it, and
  would invent one (or a closed lump). On a mannequin, the head is real and
  the hair sits on it as the model expects to see it.
- **Three-quarter view** shows the front and one side, so the shape round
  the head (the sides, the back of a bun or a ponytail) is seen, not
  guessed. A front view would hide the volume; a side view the face line.
- **Separating the hair is #43's job**, and the framing makes it easy: the
  bust is the same plain shape every time, in a colour no hair has, and the
  hair is painted in **neutral warm greys**, so the baked texture tells hair
  from bust, and the hair-colour tint (#43) has a neutral base to work on.
- **Beards** use the same bust, with no hair on the head, so a beard can be
  cut away the same way.
- Hair is kept to shoulder length (the bust ends there; chest gear stops
  long hair anyway).

## What to rent

| | Needs |
| --- | --- |
| Z-Image Turbo | fits in 16 GB of VRAM (its model card). |
| Pixal3D | about 18 GB at its standard 1536 resolution, 10–12 GB in low-VRAM mode (its README); TRELLIS.2, whose environment it uses, asks for 24 GB. |
| The environment | PyTorch 2.6 on CUDA 12.4 (TRELLIS.2's `setup.sh`), so a GPU of compute capability 7.x to 9.0, and the CUDA 12.4 toolkit (`nvcc`) to compile its extensions. |
| Disk | about 35 GB of weights, about 20 GB of environment and build, and the outputs: rent **150 GB**. |

So rent **one RTX 4090 (24 GB)**, or an L40S, RTX A6000, A100 or H100 if no
4090 is offered. **Not an RTX 5090 or other 50-series card**: CUDA 12.4
does not support them. Pick the **PyTorch** template with a `-devel` CUDA
12.4 image (for example `pytorch/pytorch:2.6.0-cuda12.4-cudnn9-devel`),
150 GB of disk, and a machine with a fast download speed (the weights are
35 GB). `setup_instance.sh` checks the GPU, `nvcc` and the disk, and stops
with the reason when one is wrong.

### Time and cost

These are estimates, not measurements: the first run should note the real
figures here.

| Step | Time on an RTX 4090 |
| --- | --- |
| `setup_instance.sh` (downloads and compiling) | 30–60 min |
| `generate_images.py`, 120 images | about 10 min |
| Culling (your time; the instance is billed meanwhile) | 10–20 min |
| `images_to_3d.py`, about 40 kept images at 1–3 min each | 40–120 min |
| Fetching the results | a few minutes |

That is about **2–4 hours**. At vast.ai's usual RTX 4090 prices
(about $0.30–0.60 an hour, plus a few cents of storage; check the current
offers), a batch like `hair_01` costs **about $1–3**. Destroy the instance
as soon as the models are home: a stopped instance still bills its disk.

## Running a batch, from scratch

What you need: a vast.ai account with credit, and an SSH key added to it
(Account → SSH Keys). No other account or key: every model the pipeline
downloads is public and ungated, so no Hugging Face token is needed.
`HOST` and `PORT` below are the instance's SSH address and port, from its
"Connect" button.

1. **Check the batch** on your machine (see the dry runs above).
2. **Rent the instance** (Search → Templates → PyTorch, as above), and
   connect: `ssh -p PORT root@HOST`.
3. **Set it up**, on the instance:

   ```sh
   cd /workspace
   git clone https://github.com/yvanvds/rpg.git
   cd rpg
   tools/asset_pipeline/setup_instance.sh
   ```

   It ends with "ready" and the next commands. It is safe to run again
   after a failure: it skips what is done.
4. **Make the images**, on the instance:

   ```sh
   conda activate trellis2
   cd /workspace/rpg
   python tools/asset_pipeline/generate_images.py asset_batches/hair_01.json --out /workspace/runs
   ```

5. **Fetch them home**, on your machine:

   ```sh
   rsync -avz -e "ssh -p PORT" root@HOST:/workspace/runs/hair_01/ asset_runs/hair_01/
   python3 tools/asset_pipeline/contact_sheet.py asset_batches/hair_01.json
   ```

6. **Cull.** Open `asset_runs/hair_01/contact_sheet.html` in a browser.
   Delete the PNG of every image that is not good enough (in
   `asset_runs/hair_01/`): the wrong shape, hair that is cut off by the
   frame, hair that isn't on the mannequin's head, a coloured background,
   text, anything that doesn't match the look. Keep the best one or two of
   each asset. Run `contact_sheet.py` again to see what is left.
7. **Send the cull back**: this deletes, on the instance, the PNGs you
   deleted, and nothing else:

   ```sh
   rsync -avz --delete --include='*.png' --exclude='*' -e "ssh -p PORT" asset_runs/hair_01/ root@HOST:/workspace/runs/hair_01/
   ```

8. **Make the models**, on the instance:

   ```sh
   export PIXAL3D_DIR=/workspace/Pixal3D PIXAL3D_WEIGHTS=/workspace/weights/Pixal3D
   python tools/asset_pipeline/images_to_3d.py asset_batches/hair_01.json --out /workspace/runs
   ```

   If it runs out of GPU memory, add `--low-vram` (or `--resolution 1024`).
   If `flash_attn` fails, prefix the command with `ATTN_BACKEND=sdpa`.
9. **Fetch the models**, on your machine, then **destroy the instance** in
   the vast.ai console:

   ```sh
   rsync -avz -e "ssh -p PORT" root@HOST:/workspace/runs/hair_01/ asset_runs/hair_01/
   ```

10. **Check one model's orientation** before cleaning the batch:

    ```sh
    tools/blender/run.sh tools/blender/cleanup_generated.py --batch asset_batches/hair_01.json --only hair_crop_side_part_1 --out /tmp/hair_check
    ```

    Open `/tmp/hair_check/hair_crop_side_part_1.glb` in Blender: in Front
    view (numpad 1) the mannequin's face must look at you, upright. The
    cleanup assumes Pixal3D's models face the camera that took the image
    along −Y; that is not yet checked on a real model. If the face is turned,
    try `--yaw-offset 70` or `-70` (or `180`) until it faces front, and fix
    the convention in `cleanup_generated.py` (or the framing's
    `view_yaw_deg`) in the same change that commits the batch.
11. **Clean the batch up**, on your machine:

    ```sh
    tools/blender/run.sh tools/blender/cleanup_generated.py --batch asset_batches/hair_01.json
    ```

    It writes `assets/generated/hair_01/<id>_<n>.glb` and lists each as a
    draft in `tools/asset_manifest.json`. Committing them, with a
    `CREDITS.md` row for the batch (made for this project, CC0), is the
    issue that uses the batch (#43 for `hair_01`).

## The cleanup

For every raw model, `cleanup_generated.py`:

- welds the vertices glTF split at UV seams, joins the meshes, and turns the
  model to face −Y (Blender's front; glTF's and Godot's +Z), undoing the
  framing's `view_yaw_deg`;
- scales it so its longest side is the asset's `size_m` (1 unit = 1 m), and
  puts the origin at the base or centre of its bounding box (by kind);
- decimates it to the kind's triangle budget (**LOD0**), unwraps it, and
  bakes the raw model's base colour onto it at the kind's texture size.
  Metallic and roughness are dropped: the material is matte, for the
  painterly shaders;
- decimates LOD0 to the kind's `lod_ratios` (**LOD1**, **LOD2**), sharing
  its texture and UVs;
- writes one `.glb` with the meshes `<id>_<n>_LOD0`, `_LOD1` and `_LOD2`, and
  prints each LOD's triangle count and the model's size.

The budgets (LOD0 triangles; LOD1 and LOD2 are ½ and ¼, a creature's 0.4
and 0.15):

| Kind | LOD0 | Texture | Default size |
| --- | --- | --- | --- |
| hair | 12,000 (with the bust) | 1024 | 0.45 m |
| beard | 8,000 (with the bust) | 1024 | 0.45 m |
| prop | 4,000 | 1024 | 1.0 m |
| weapon | 3,000 | 1024 | 1.0 m |
| gear | 8,000 | 2048 | 0.6 m |
| creature | 20,000 | 2048 | 1.5 m |

To try it without a GPU run, on a dense stand-in:

```sh
tools/blender/run.sh tools/blender/sample_dense_glb.py --out /tmp/raw/hair_crop_side_part_1.glb
tools/blender/run.sh tools/blender/cleanup_generated.py --batch asset_batches/hair_01.json --in /tmp/raw --out /tmp/clean
```

On the stand-in (483,840 triangles, turned −35° like the hair framing) it
prints, in about 10 s:

```
hair_crop_side_part_1: raw 483840 triangles -> /tmp/clean/hair_crop_side_part_1.glb
  size 0.450 x 0.229 x 0.372 m (x, y, z; z up), origin at the base, albedo 1024 px
  LOD0: 11940 triangles (budget 12000)
  LOD1: 5970 triangles (budget 6000)
  LOD2: 2984 triangles (budget 3000)
```

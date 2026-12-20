# AI asset pipeline

The runbook for making a batch of assets with the AI asset pipeline
([Design: Art direction](DESIGN.md#art-direction), #42). One batch is one
session on a rented GPU:

1. Claude writes a **prompt batch**, `asset_batches/<batch>.json`.
2. **Text to image**: `generate_images.py` makes every variant with
   Z-Image Turbo.
3. **Culling**: Claude culls the bad images in the session, following the
   [culling criteria](#culling-criteria), and logs why each image was kept
   or dropped in `cull.json`; `cull.py` applies the log (#136). The session
   never waits for the owner: the owner audits the log afterwards, from the
   contact sheet, for the first few sessions.
4. **Image to 3D**: `images_to_3d.py` turns the kept images into raw models
   with Pixal3D.
5. **Cleanup**: `tools/blender/cleanup_generated.py`, on your own machine,
   turns the raw models into game assets in `assets/generated/<batch>/`.
6. **Triage**: the owner reviews the cleaned models in a Godot triage app
   and tags each one (#135); see [Queue and triage](#queue-and-triage).

Steps 2 to 4 run on the rented GPU; 1, 5 and 6 do not need one. Rigging
creatures (UniRig) is a later issue.

Some kinds make a **texture**, not a model: the bark and leaf clusters of the
procedural trees. Their images skip steps 4 and 5: `cut_out.py` removes a
leaf cluster's background on the GPU, and `finish_textures.py`, on your own
machine, makes the textures. See [Tree textures](#tree-textures).

The models' licences, and why the pipeline never loads RMBG-2.0 or MoGe-2,
are in [Design: AI pipeline licences](DESIGN.md#ai-pipeline-licences).

## Queue and triage

Decided on 2026-12-15 (#132); the decisions and their reasons are in
[Design: Queue and triage](DESIGN.md#queue-and-triage). **It is a work in
progress**: the tag vocabulary, the recurrence threshold, the culling
criteria and the estimate's figures are first guesses and will change.

- Issues don't rent GPUs. An issue that needs models (new ones or
  regenerations) adds requests to the **queue**; a session empties the
  whole queue, and runs only when the owner says "run the queue", within a
  budget and a maximum duration the owner approved for it
  ([Unattended sessions](#unattended-sessions)). The queue and the triage
  verdicts that feed it: #133.
- Before that, Claude gives **one estimate** of how long the owner's
  laptop must stay on, and what it costs, to empty the queue: #134.
- In the session, **Claude culls the images** by written criteria and logs
  every decision: #136; see [Culling criteria](#culling-criteria).
- After the cleanup, **the owner triages** the cleaned models in a Godot
  app, tagging each `keep`, `reroll`, `reprompt`, `cleanup:<defect>` or
  `drop`, with an optional note (required for `reprompt`): #135. `keep`
  approves the asset; a `cleanup:<defect>` becomes a pipeline issue only
  once it recurs, and until then the asset is rerolled.

Those issues add the procedures here. The queue, the verdicts and the tool
that connects them (#133), the estimate (#134) and the triage app (#135)
are below; the culling (#136) is in [Culling criteria](#culling-criteria)
and step 7 of [Running a batch](#running-a-batch-from-scratch).

### The queue files

Three data files, and `tools/asset_pipeline/asset_queue.py`, which
validates all three before every command and refuses to do anything while
one of them is wrong. (It is not called `queue.py`: a file of that name
next to the pipeline's scripts would hide Python's own `queue` module from
them, and the GPU libraries import it.)

- **The queue**, `asset_batches/queue.json`: `{"_comment": …, "requests":
  [...]}`, one request per line. A request is an asset entry in the
  [batch format](#writing-a-batch) (`id`, `kind`, `prompt`, `style`,
  `framing`, `variants`, `seed`, and `size_m`, `triangles`, `note` when
  wanted), plus:

  | Key | What it is |
  | --- | --- |
  | `reason` | `new`, `reroll` (same prompt, new seed) or `reprompt` (a new prompt). |
  | `source` | Where it came from: `"#N"`, the issue that asked for it, or `"<batch>/<id>_<n>"`, the verdict. |
  | `replaces` | For a `reroll` or `reprompt` only: `"<batch>/<id>"`, the asset it makes again. |
  | `review_note` | The owner's note from the verdict, if any. |
  | `needs_prompt` | `true` on a `reprompt` whose prompt Claude hasn't rewritten yet. A session refuses to start while one is in the queue. |
  | `session` | The batch that took the request. Absent while it waits. |

  An id is used once among the waiting requests, and once in each session;
  taken requests stay in the queue, as the record of what each session
  made and why.
- **The vocabulary**, `tools/asset_pipeline/review_tags.json`: each tag's
  `action` (`approve`, `reroll`, `reprompt`, `tally`, `drop`), whether it
  needs a note (`note_required`), the `description` the triage app shows,
  and `tally_threshold`, how many cleaned models must carry a
  `cleanup:<defect>` tag before it becomes a pipeline issue (now 3). A
  tally tag is named `cleanup:<defect>`, and only a tally tag is; once its
  pipeline issue is filed, the issue's number goes in its `issue`. The
  vocabulary and the threshold are first guesses (#132): change them
  there, never in code.
- **The verdicts**, `tools/asset_reviews.json`, committed next to
  `asset_manifest.json`, and written by the triage app (#135). Keyed by
  `<batch>/<id>_<n>`, one cleaned model each:

  ```json
  "props_01/crate_2": {"tag": "cleanup:streaks", "note": "streaks down the lid", "in_source_image": false, "date": "2026-12-20", "files": ["res://assets/generated/props_01/crate_2.glb", "res://assets/generated/props_01/crate_2_condition.png"], "applied": "2026-12-21", "previous": [{"tag": "keep", "note": "", "in_source_image": false, "date": "2026-12-19", "files": ["…"], "applied": "2026-12-19"}]}
  ```

  `in_source_image` says the problem was already visible in the source
  image (which feeds the culling criteria, #136). `applied` is the date
  `apply-reviews` carried the verdict out; it is absent until then. A
  later verdict on the same model replaces the earlier one, which moves to
  the end of `previous`. A tag that has left the vocabulary stays valid on
  a verdict that was already applied, and in `previous`.

### Adding requests (in an issue)

An issue that needs models adds requests to the queue, and commits the
queue; it never rents a GPU itself.

```sh
# New assets, from a file in the batch format (an entry may also carry reason, source and replaces):
python3 tools/asset_pipeline/asset_queue.py add new_props.json --source '#140'
# One new asset, from flags (with no --seed, it gets one past every seed its id used so far):
python3 tools/asset_pipeline/asset_queue.py add --source '#140' --id oak_stool --kind prop \
    --prompt "three-legged oak stool" --style painterly_v5 --framing prop_3q --variants 4
# Make an existing asset again, with a new seed and the same prompt (a reroll):
python3 tools/asset_pipeline/asset_queue.py add --source '#140' --replaces props_01/crate
# The same with a new prompt (a reprompt), ready at once:
python3 tools/asset_pipeline/asset_queue.py add --source '#140' --replaces props_01/crate \
    --prompt "iron-banded oak crate with rope handles" --review-note "every variant lost its handles"
python3 tools/asset_pipeline/asset_queue.py list
```

With `--replaces`, the request starts from the replaced asset's batch
entry, with a seed past every seed its id has used, and each entry flag
given (`--prompt`, `--variants`, `--style`, `--note`…, but not `--id`)
replaces that key. `--reason` defaults to `reroll`, or to `reprompt` when
`--prompt` is given; a reprompt with its `--prompt` is ready at once, and
one without waits with `needs_prompt` until Claude rewrites it (see
[Running the queue](#running-the-queue), step 2). `--review-note` sets the
request's `review_note`. If the asset is already waiting, the flags change
that request instead. A flag the command would not use is refused: a
`--prompt` on a `--reason reroll`, `--id` with `--replaces`, an entry flag
next to a file, `--review-note` without `--replaces`.

Check what you add with `--dry-run` first; every command takes it, and
writes nothing with it.

### Estimating a session

Before the owner says "run the queue", Claude gives them the estimate:

```sh
python3 tools/asset_pipeline/asset_queue.py estimate --extensions-archive   # an RTX 4090 or L40S; without it on other GPUs
python3 tools/asset_pipeline/asset_queue.py estimate --price 0.45          # a price an hour instead of the range
python3 tools/asset_pipeline/asset_queue.py estimate --json                # the same, as JSON (for the triage app, #135)
```

For the queue's ready requests (waiting, and not a reprompt still waiting
for its prompt), it prints, each as a range:

- **how long the laptop must stay on**: the whole GPU session (the laptop
  drives it) and then the local steps, the Blender cleanup and the
  texture finishing, which are easy to forget;
- the **GPU hours** (renting, setup, images, culling, image to 3D, Draco,
  cut-outs and fetching, all billed);
- the **cost**: the GPU hours at timings.json's price range (or `--price`),
  plus storage;
- the **counts** it used (images, and the models and textures the culling
  keeps, one or two of each asset's images; the texture kinds need no 3D
  step and no cleanup), and a line per step with its figure and where the
  figure comes from.

When verdicts wait to be applied, it adds a line for them (and `--json` a
`triage` object): how many rerolls and reprompts `apply-reviews` would
queue and how many waiting requests it would withdraw, worked out on a
copy of the queue, and the estimate after it, with
every waiting request counted (a reprompt's prompt is rewritten before the
session, step 2 of [Running the queue](#running-the-queue)), and any
verdict `apply-reviews` couldn't carry out. The triage app shows it.

An empty queue estimates zero, and says so. It is standard library only,
and needs no key and no network: the real price cap is still
`vast_session.py up`'s. The budget and maximum duration the owner approves
(CLAUDE.md) are based on the estimate; leave some room over its high end.

The figures are in **`tools/asset_pipeline/timings.json`**, and nowhere
else: each step's starting range of seconds per unit (per session, image,
model, texture or cut-out; on the GPU or the laptop; the cleanup also per
kind), how many images of an asset the culling keeps, the GPU price range
an hour and the storage. The starting figures come from the first run (an
RTX 4090, 2026-12-14) and #111; several are guesses (its `_comment` says
which). Once sessions are recorded, a step's figure is the **median of its
last few recorded sessions** (`recent`), give or take `margin`; a step
nothing recorded yet keeps its starting figure.

**Recording a session.** At the end of every session, record its real
times, so the next estimate improves:

```sh
python3 tools/asset_pipeline/asset_queue.py record-session queue_01 --gpu "RTX 4090" --extensions-archive \
    --images-log "$RPG_ASSET_DATA/queue_01/generate_images.log" \
    --models-log "$RPG_ASSET_DATA/queue_01/images_to_3d.log" \
    --cleanup-report /tmp/queue_01_cleanup.json \
    --step rent=6m --step setup=35m --step culling=14m/96 --step fetch=4m --step finish_textures=20s/4 --dry-run
```

then again without `--dry-run`, and commit `timings.json`. It reads what
the scripts already log:

- `--images-log`: `generate_images.py`'s output, and `--models-log`:
  `images_to_3d.py`'s (run them with `2>&1 | tee` into the batch's run
  directory, and fetch the logs with the results). Their progress lines
  give the time and the count. A log may hold several runs (a rerun to
  retry what failed, appended with `tee -a`): each run's clock starts at 0,
  so the time is the sum of each run's last time. `images_to_3d.py`'s times include each
  model's Draco compression, so draco is recorded as 0.
- `--cleanup-report`: `cleanup_generated.py --report FILE`'s file, which
  gives each model's time; the session's batch gives its kind.

Note the rest yourself, and pass each as `--step STEP=TIME[/COUNT]` (TIME
in seconds, or with `s`, `m` or `h`; COUNT, how many units, for every step
not timed per session): `rent` (from `vast_session.py up` to its address),
`setup` (`setup_instance.sh`; `setup_archive` with `--extensions-archive`,
else `setup_compile`), `culling` (per image), `cut_out` (per cut-out),
`fetch`, `finish_textures` (per texture), and any step the logs missed.
`--date` (default today) and `--gpu` say when and on what.

### Triaging the models

The owner triages a session's cleaned models in the triage app, a Godot
scene that shows them with the game's own shader, importer and light:

```sh
./triage
```

`./triage` works from any directory and passes extra arguments on to
`godot`. Without it, run from the repo root:
`godot --path . res://scenes/debug/asset_triage.tscn`.

![The triage app on the test set's beard bust: the list, the model turning, the source image, the cleanup's numbers, the tags and the queue's estimate](images/asset_triage.jpg)

The layout fits whatever window the app gets (#142): the list, the view
and the side column share its width, the verdict and the estimate share
the side column's height, and each panel scrolls, and its long lines wrap,
when its content doesn't fit.

- **The list** (left): every cleaned model of the manifest
  (`cleanup_generated.py`'s, with its provenance) whose files are all
  `draft` and that has no verdict in `tools/asset_reviews.json`. "Show
  triaged" lists the ones with a verdict too (its tag beside it, and
  whether it was applied), so a verdict can be changed before
  `apply-reviews` carries it out.
- **The view** (middle): the model's LOD0 in the painterly prop shader,
  with its albedo, normal map and condition mask, under the review light:
  `render_cleanup_review.gd`'s own code. Drag to turn it, scroll to zoom;
  F, S and T show the front, the right side and the top, orthographic, as
  `--ortho` does; O goes back to turning it; L steps through the LODs. The
  line under it names the LOD and its triangles.
- **The verdict** (right): the source image, small, from
  `$RPG_ASSET_DATA/<batch>/<id>_<n>.png` (else `asset_runs/`; it is never
  committed, and the view says when it is missing), to judge whether a
  problem was already in it; the cleanup's numbers from the batch's
  `cleanup_report.json` (triangles per LOD and the ceiling, the error and
  the tolerance, the lean and the oval before and after, the pieces and
  the fragments dropped, and the cast shadows dropped from its base and
  how many of them were fused to it), each
  one past its bound flagged (the shadows never are: dropping them is the
  fix); a button per
  tag of `review_tags.json` (its description as the tooltip), and for the
  `cleanup:` tags a list of the defects and a Cleanup button (no defect is
  picked until the owner picks one, and Cleanup stays off until then: a
  default would feed the tally a defect nobody saw; the pick clears on
  every other model); the note
  (required for `reprompt`); "Already visible in the source image";
  Previous and Next (P and N). Each verdict is written to
  `tools/asset_reviews.json` at once, so nothing is lost when the app is
  closed, and the model leaves the list.
- **The estimate** (right, below): `asset_queue.py estimate --json`, run
  again after each verdict: how long the laptop must stay on, the GPU
  hours and the cost, the request counts, and what this triage adds. When
  `python3` or the script fails, it shows the error, not a number.

The app only writes `tools/asset_reviews.json` (Godot's JSON would write
the queue's and the batches' integers as floats, which their validation
rejects). It never starts, stops or contacts a GPU session, and never
applies the verdicts: Claude runs `apply-reviews` (step 1 of
[Running the queue](#running-the-queue)), then commits the verdicts with
what they changed.

The cleanup's numbers come from `assets/generated/<batch>/cleanup_report.json`,
which `cleanup_generated.py` keeps beside the cleaned assets (the same as
`--report`'s, merged with earlier runs', so an `--only` run updates just
its models), and which is committed with them, as build data (it is not
in the manifest). Each model's `bounds` are the cleanup's own: the lean
after squaring up at most 1° (LOD0's tolerance keeps a wall's angle to
within about 0.8°, and 2° shows), the oval after rounding up under
1.02 : 1 (rounder is round enough), the shell in one piece, and at most
1% of its area dropped as fragments (as much as that may be a part that
broke off); and LOD0 under its ceiling and within its tolerance.

### Running the queue

Only when the owner says "run the queue", and only within the budget and
maximum duration the owner approved for the session (see
[Unattended sessions](#unattended-sessions)):

0. **Estimate it**, and give the owner the estimate before asking for the
   budget and duration ([Estimating a session](#estimating-a-session)):
   `asset_queue.py estimate`. Redo it after step 2 if a reprompt became
   ready.
1. **Apply the verdicts** the owner gave since the last session, and look
   at the tally:

   ```sh
   python3 tools/asset_pipeline/asset_queue.py apply-reviews --dry-run
   python3 tools/asset_pipeline/asset_queue.py apply-reviews
   python3 tools/asset_pipeline/asset_queue.py tally
   ```

   Per verdict not applied yet:

   | Tag's action | What `apply-reviews` does |
   | --- | --- |
   | `approve` (`keep`) | Sets the asset's entries in `tools/asset_manifest.json` to `approved`: the verdict's `files`, and every entry whose provenance is that batch, id and variant. Withdraws a waiting request that makes the asset again (see below). |
   | `reroll` | Queues the asset's batch entry again with a seed past every seed its id has used (in every batch and in the queue); `reason` `reroll`. |
   | `reprompt` | The same, with `reason` `reprompt` and `needs_prompt`: not ready until Claude rewrites the prompt. |
   | `tally` (`cleanup:<defect>`) | Counts towards the tally, and queues a reroll. |
   | `drop` | Removes the asset's files (and their `.import` files) and their manifest entries. Withdraws a waiting request that makes the asset again (see below). |

   An asset that is already waiting in the queue is not queued twice
   (two variants of one asset rerolled make one request); a reprompt turns
   a waiting reroll of it into a reprompt. A `keep` or `drop` withdraws the
   waiting request whose `replaces` is that asset (a session has not taken
   it yet), and prints which (#148): the owner changed a reroll verdict to
   `keep` or `drop` in the triage app's "Show triaged", so the reroll is
   no longer wanted. It stays, and `apply-reviews` says why, while another
   variant's verdict on the same asset still queues it. A request a session
   took is never withdrawn. It carries out every verdict or
   none: one it can't (the batch is gone, a file isn't in the manifest)
   stops it before it writes anything. Commit the manifest, the queue,
   the verdicts and the removed files together.

   `tally` lists, per `cleanup:` tag, how many cleaned models carry it
   across every batch, and the ones at or over the threshold under "to
   file". For each of those, file a `bug` issue for the pipeline (the
   models it names are its evidence), then put its number in the tag's
   `issue` in `review_tags.json`, so the next tally says it is filed.
2. **Rewrite the reprompts.** `list` shows each request that needs a new
   prompt, with the owner's note. Rewrite its `prompt` in
   `asset_batches/queue.json` by the note and the rules in
   [Writing a batch](#writing-a-batch), then delete its `"needs_prompt":
   true`.
3. **Make the session's batch**, named like any batch:

   ```sh
   python3 tools/asset_pipeline/asset_queue.py session queue_01 --dry-run
   python3 tools/asset_pipeline/asset_queue.py session queue_01
   ```

   It writes every waiting request, as a plain batch entry, to
   `asset_batches/queue_01.json`, and marks them taken by `queue_01`. It
   refuses while a reprompt still needs its prompt, when nothing is
   waiting, and when the batch exists. Commit the batch and the queue.
4. **Run the batch** as any other, with the scripts unchanged:
   [Running a batch](#running-a-batch-from-scratch), from the dry runs to
   the cleanup. Keep the logs of `generate_images.py` and `images_to_3d.py`
   and run the cleanup with `--report`, and note the times of the other
   steps, the culling (step 7, from the first image read to `cull.py`'s
   run) among them.
5. **Record the session**, once the instance is destroyed and the cleanup
   is done: `asset_queue.py record-session NAME`
   ([Estimating a session](#estimating-a-session)). Commit `timings.json`.
   Commit the cleaned assets with the batch's `cleanup_report.json`. The
   owner then triages them in the triage app
   ([Triaging the models](#triaging-the-models)) and, while the audit
   lasts, checks Claude's culling
   ([Auditing the culling](#auditing-the-culling)); the next "run the
   queue" starts again at 0.

## The files

| File | What it is |
| --- | --- |
| `asset_batches/<batch>.json` | A prompt batch. Committed. |
| `asset_batches/queue.json` | The request queue: what the next session makes, and what each past session took. Committed. See [The queue files](#the-queue-files). |
| `tools/asset_pipeline/review_tags.json` | The triage vocabulary: each tag's action, whether it needs a note, and the tally threshold. |
| `tools/asset_reviews.json` | The owner's triage verdicts on the cleaned models. Committed. |
| `tools/asset_pipeline/asset_queue.py` | The queue and the verdicts: `add`, `apply-reviews`, `tally`, `session`, `list`; and the estimate: `estimate`, `record-session`. See [Running the queue](#running-the-queue). |
| `tools/asset_pipeline/timings.json` | The figures the estimate uses: per step, a range of seconds per unit; the GPU price and storage; and the recorded sessions. See [Estimating a session](#estimating-a-session). |
| `tools/asset_pipeline/styles.json` | Style blocks (the painterly look, in our own words), framing presets (view, lighting, background, image size, and the view's turn and field of view) and the forbidden terms. |
| `tools/asset_pipeline/kinds.json` | Per kind of asset: whether it makes a model or a texture. For a model, LOD0's triangle ceiling and error tolerance, the LOD ratios, the texture size, the default size in metres, where the origin goes and whether it is squared up or rounded up; for a texture, its finish (tile or cut out) and its size. |
| `tools/asset_pipeline/batch.py` | The batch format and its validation, shared by every script. |
| `tools/asset_pipeline/generate_images.py` | Text to image (Z-Image Turbo). |
| `tools/asset_pipeline/cull.py` | Applies Claude's cull log, `cull.json`: moves the dropped images into `culled/`. See [Culling criteria](#culling-criteria). |
| `tools/asset_pipeline/contact_sheet.py` | The contact sheet for auditing the culling: each image with its verdict and reason. |
| `tools/asset_pipeline/images_to_3d.py` | Image to 3D (Pixal3D), for the model kinds. |
| `tools/asset_pipeline/cut_out.py` | Background removal (BiRefNet) for the cut-out texture kinds (leaf clusters): writes each kept image's matte. |
| `tools/asset_pipeline/finish_textures.py` | Kept image to game texture, on your machine: tiles the bark, cuts out the leaf clusters. See [Tree textures](#tree-textures). |
| `tools/asset_pipeline/setup_instance.sh` | Prepares a fresh GPU instance; writes `/workspace/rpg_env.sh`, which every shell there sources. |
| `tools/asset_pipeline/vast_session.py` | Rents, checks and destroys a vast.ai instance within an approved budget, on your machine: `up`, `status`, `down`. See [Unattended sessions](#unattended-sessions). |
| `tools/asset_pipeline/instance_check.sh`, `memcheck.sh` | The machine checks `vast_session.py up` runs on a new instance: the GPU, VRAM, `nvcc`, free disk, and the memory integrity check. |
| `tools/asset_pipeline/deadman.sh` | The dead-man switch: on the instance, destroys it at the session's deadline. |
| `tools/asset_pipeline/fake_vast.py` | A stand-in for vast.ai's CLI, `ssh` and `scp`, for the tests. |
| `tools/blender/cleanup_generated.py` | Raw model to game asset (Blender, one process per model). |
| `tools/blender/fit_hair.py` | Cuts the hairstyles and beards `tools/blender/hair_styles.json` lists out of their cleaned busts and fits them to the base body, into `assets/hair/` (docs/DESIGN.md, "Hair and beards"). Being replaced by procedural hair (#179). |
| `tools/blender/make_mannequin_bust.py` | Makes `tools/blender/mannequin_bust.json`, the mannequin bust the cleanup turns hair and beards by, from a raw bust with a short, symmetric style. See [Mannequin busts](#mannequin-busts). |
| `tools/blender/sample_dense_glb.py` | Dense stand-in raw models (a hair bust, one with a braid behind one shoulder, a messy chest, a slatted crate, a leaning box, an open bin, an oval barrel, a vase with a cast shadow, a pair of boots, a vase on a plinth with a cast shadow fused to it, a leafy shrub), to try the cleanup without a GPU run. |
| `tools/render_cleanup_review.gd` | Renders the cleaned models in the painterly prop shader, to check them by eye. |
| `triage`, `scenes/debug/asset_triage.tscn` | The triage app (`./triage` opens it): the owner tags the cleaned models (`scripts/debug/asset_triage.gd`, its data in `asset_triage_data.gd`). See [Triaging the models](#triaging-the-models). |
| `$RPG_ASSET_DATA/<batch>/` | The raw outputs: `<id>_<n>.png` (the kept images), `manifest.json`, `cull.json` (Claude's cull log), `culled/<id>_<n>.png` (the dropped images, kept home for the audit), `contact_sheet.html`, `mattes/<id>_<n>.png` (a cut-out's matte), `models_raw/<id>_<n>.glb` (Pixal3D's output, 40–50 MB each; stays on the instance) and `models/<id>_<n>.glb` (the same, Draco-compressed to about 8 MB; fetched home). **Never committed.** See [The data directory](#the-data-directory). |
| `tests/fixtures/asset_batches/two_images.json` | The smallest real batch (one prop, two variants): the tests' fixture, and the quick check of a new instance. |
| `tests/fixtures/asset_batches/framing_check.json` | One asset per single-object framing (gear, weapon, prop) in `painterly_v5`: the tests pin its full prompts. |
| `assets/generated/<batch>/` | The cleaned assets: per kept model four files, a `.glb` (its LODs) and its three textures beside it, `<id>_<n>_albedo.png` and `<id>_<n>_normal.png` (which the `.glb` references, not embeds, so Godot's import extracts nothing; #147) and `<id>_<n>_condition.png`; per kept texture image a `<id>_<n>.png`; and the cleanup's report on its models, `cleanup_report.json` (build data, not in the manifest). Committed, as drafts in `tools/asset_manifest.json` with their provenance, with one `CREDITS.md` row per batch and the folder's `LICENSE.txt`. |

Every script takes `--dry-run`: it validates the batch and prints its plan,
without a GPU and without writing anything. Run them on a new batch before
renting anything:

```sh
python3 tools/asset_pipeline/generate_images.py asset_batches/hair_01.json --dry-run
python3 tools/asset_pipeline/contact_sheet.py asset_batches/hair_01.json --dry-run
python3 tools/asset_pipeline/images_to_3d.py asset_batches/hair_01.json --dry-run
python3 tools/asset_pipeline/cut_out.py asset_batches/trees_01.json --dry-run
python3 tools/asset_pipeline/finish_textures.py asset_batches/trees_01.json --dry-run
python3 tools/blender/cleanup_generated.py --batch asset_batches/hair_01.json --dry-run
tools/asset_pipeline/setup_instance.sh --dry-run
python3 tools/asset_pipeline/vast_session.py --dry-run up --budget 5 --max-hours 4
python3 tools/asset_pipeline/asset_queue.py apply-reviews --dry-run
```

`tests/test_asset_pipeline.gd` runs these in the GUT suite, on `hair_01` and
on a broken fixture batch, which every script must reject. It pins the full
prompts `generate_images.py --dry-run` prints for `framing_check` and the
concrete-terms warning, and runs every dry run on the committed test
sets, `test3d_01` and `test3d_02`, in the `painterly_v3` they were made
with. It also checks
`setup_instance.sh`'s plan (the steps a rerun skips, the conda it picks, the
extensions archive), runs `images_to_3d.py --fake` on `two_images` to see a
failed image listed while the rest are made, and checks `RPG_ASSET_DATA`.
On `trees_01`, it checks every dry run plans the bark and leaf clusters as
textures, never models, and (when `python3` has Pillow and NumPy) runs
`cut_out.py --method key` and `finish_textures.py` on stand-in images: the
bark's opposite edges must meet, the leaf cluster's background must be gone
and its stem at the bottom centre.
`tests/test_asset_cull.gd` runs `cull.py` and `contact_sheet.py` on a
scratch batch with sample PNGs: exactly the dropped images move to
`culled/` (and a verdict changed to kept moves one back), a log missing an
image or an entry without a reason is refused and nothing moves, an asset
with none kept is warned about, `--dry-run` moves nothing, and the contact
sheet shows each verdict and its reason, with the dropped images dimmed.
`tests/test_asset_queue.gd` runs `asset_queue.py` on a scratch project
(`--root`): `keep` approves, `reroll` queues an unused seed, `drop`
removes, three `cleanup:streaks` reach the threshold and two don't, a
session's batch passes `generate_images.py --dry-run` and is refused while
a reprompt waits, `add --replaces` with `--prompt` queues a ready reprompt
from the replaced entry and refuses a flag it would not use, a bad file
is rejected, and no `--dry-run` writes; and
on the repo, every approved model with a pipeline provenance has an
applied `keep`.
`tests/test_asset_queue_estimate.gd` runs `estimate` and `record-session`
on a scratch queue and `timings.json`: the laptop stays on longer than
the GPU runs (the cleanup is added), a queue of textures has no 3D step,
the extensions archive shortens the setup, recorded times (the median of
the recent sessions) replace the starting figures, an empty queue
estimates zero, and the verdicts not applied yet are estimated apart.
`tests/test_asset_triage.gd` runs the triage app on a scratch project: it
lists exactly the draft models with no verdict, the verdicts it writes pass
`asset_queue.py`'s validation (byte for byte as it writes them), a
`reprompt` without a note is refused, a tag added to `review_tags.json`
adds a button, a model tagged `keep` leaves the list (on a model Godot
writes, and with Blender on the sample box the cleanup makes), Cleanup
writes nothing until a defect is picked and the pick clears on the next
model, every panel stays inside a 1280×720 and a 2560×1440 window, and the
estimate panel shows the laptop time, or the error when the script fails.
`tests/test_vast_session.gd` runs `vast_session.py` against `fake_vast.py`
(a machine that fails its checks, a switch that doesn't arm, an error and a
SIGTERM mid-way, a budget too small), `deadman.sh` against a fake `curl`,
and the machine checks against a fake `nvidia-smi` and `md5sum`.

## The data directory

The raw outputs go in `$RPG_ASSET_DATA/<batch>/`, or in `asset_runs/<batch>/`
in the repo when `RPG_ASSET_DATA` is not set (every script also takes
`--out`). The **kept images are the one part that can't be made again**, and
`git clean -fdx` deletes `asset_runs/` with everything else git ignores, so
on your machine keep them outside the checkout:

```sh
echo 'export RPG_ASSET_DATA=~/rpg-asset-data' >> ~/.bashrc
export RPG_ASSET_DATA=~/rpg-asset-data
```

The commands below use `$RPG_ASSET_DATA`. On the instance,
`/workspace/rpg_env.sh` sets it to `/workspace/runs`.

## Writing a batch

The format is documented at the top of `tools/asset_pipeline/batch.py`. Each
asset has an `id`, a `kind`, a `prompt`, a `style` block, a `framing`
preset, a number of `variants` and a `seed` (variant *n* uses seed + *n* −
1), and optionally `size_m` (the longest side of the finished model, in
metres), `triangles` (its own LOD0 ceiling, instead of its kind's; see
[The cleanup](#the-cleanup)) and a `note`. The batch's `batch` is its file
name.

- The **prompt** describes only the subject, in plain words. The framing
  preset wraps it in the view, lighting and background, and the style block
  adds the look; the full prompt is printed by `generate_images.py
  --dry-run`.
- Never name a game, studio or artist, and never write "in the style of":
  the scripts reject a prompt (or style block) with a term from
  `forbidden_terms` in `styles.json`. Describe the look instead.
- **Materials, condition and accents go in the asset's own prompt**, never
  in a style block (see [Style blocks](#style-blocks)). A prompt for
  partial armour says what is *not* there ("a breastplate only, no arm or
  shoulder armour"), or it grows into a full suit.
- With the single-object framings (`prop_3q`, `weapon_side`,
  `gear_ghost_3q`, and `leaf_cluster_flat`), the prompt **starts without an
  article**: their template begins "Exactly one {subject}", so write
  "three-legged oak stool", not "a three-legged oak stool".
- A model kind's framings are for image-to-3D: one whole object, centred,
  flat shadowless light, a plain light grey background, a long lens. The
  texture kinds have their own (see [Tree textures](#tree-textures)). A
  framing says which kinds it is for.
- Give **furniture** (a table, a chair, a shelf, a bench) the kind
  `furniture` and **containers** (a chest, a crate, a cabinet) the kind
  `container`, not `prop`: they are props whose walls the cleanup squares
  up (see [Squaring up](#squaring-up)). Give **vessels** (a barrel, a
  bottle, a jar, a pot, a bucket, a column) the kind `vessel`: props whose
  footprint the cleanup rounds up (see [Rounding up](#rounding-up)). Keep
  `prop` for the rest (a lantern, an anvil, a rock, a mushroom), and for
  anything oval on purpose (an oval tub).
- Use the style block **`painterly_v5`** for models. `painterly_v1` is kept only for
  old batches, and `painterly_v3` only for the two test batches made with
  it, `test3d_01` and `test3d_02` (see [The test set](#the-test-set)).
- Four variants per asset is a good start: culling keeps the best one or
  two.

### Style blocks

The first GPU session (2026-12-14, #90) tried five versions of the style
block on 36 varied assets (trees, furniture, objects, weapons, clothing,
hair), with the same seeds. **`painterly_v5`** is the best of them and the
default; `painterly_v1` (chunky forms, flat colour) read as a mobile-game
cartoon, the look [Art direction](DESIGN.md#art-direction) moved away from.

**A style block never names a concrete thing**, not even as an example or
an exception. The model puts whatever the style names into every asset:

- v2 named "wrought iron, brass": the mossy boulder got iron bands, the oak
  tree brass fittings, a potion a brass ring.
- v4 said "natural things such as trees, plants and rocks": plants appeared
  in goggle lenses and grass under objects.

So v5 talks only about the look ("made only of the materials its
description names", "natural things stay entirely natural"), and each
asset's prompt names its materials. Every script warns (on stderr; the run
goes on) when a style block names one of the `concrete_terms` in
`styles.json`, a short list of materials, plants and parts.

**Condition is not a style either.** A weathered style block
(`painterly_v5_weathered`) was tried and barely changed the images. Wear is
per instance, in the material (#89; see
[Art direction](DESIGN.md#art-direction)), so assets are made in their
normal condition and there are no weathered style blocks.

### The single-object framings

- `prop_3q` (props, creatures) and `weapon_side` (weapons) begin
  "**Exactly one** {subject}": with "A single", the model sometimes drew
  two objects (two staffs, two axes).
- Both end "with no ground, grass or base under it". **That phrase is
  untested**: without it, v5's mushrooms and pine still had grass tufts at
  their base. Check it in the next GPU session.

### The gear framing

Clothing and armour (kind `gear`) use **`gear_ghost_3q`**: the garment
**worn by an invisible man**, keeping the rounded shape of a
broad-shouldered male torso with no body, mannequin, stand or hanger in
sight, in a three-quarter view from slightly in front. What was tried:

- **On `prop_3q`, or on a dress form, clothing failed.** The model draws a
  dress form as female whatever the prompt says, so a breastplate came out
  bra-shaped and a tunic a dress. A linen garment disappeared into an
  off-white form, and a blue-grey form tinted the garment.
- **A dark male mannequin** grew arms despite "no arms", and steel armour
  vanished into it. Rejected.
- **The invisible body** gave the coat, tunic and vest as clean garment
  shapes with nothing to cut away, and Pixal3D turned the coat and tunic
  into good 3D shells. The breastplate grew into a full suit of armour with
  arms, so partial armour must say so in its prompt. A ghost garment is
  hollow and open, so its cloth is all there is of it, a sheet thinner
  than a voxel of the shell: remeshed as it is, it breaks up as leaves do,
  and the cleanup tells the two apart (see [Thin gear](#thin-gear); #141).

### The hair_01 framing

`hair_01` (for #43) is 20 hairstyles and 10 beards, all in `painterly_v5`
(#43 had not generated it when v5 replaced v1) and all with the framing
`hair_on_mannequin_3q`, which the first GPU session left unchanged (its
busts and beards looked good): the hair (or beard) **on a bald, featureless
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
  `tools/blender/fit_hair.py` does it for the approved busts, by where each
  face lies against a bald bust and by its colour, and fits the hair to the
  base body (docs/DESIGN.md, "Hair and beards"). **This method is being
  replaced**: since #179 hair is made procedurally, with no AI images or
  models, so make no new hair or beard batches.
- **Beards** use the same bust, with no hair on the head, so a beard can be
  cut away the same way.
- Hair is kept to shoulder length in this framing (the bust ends there).
  That is a limit of the framing, not of the game's hair: hairstyles don't
  stop at the shoulders (docs/DESIGN.md, "Hair and beards").

### The hair_key_01 framing (tried, not chosen)

`hair_key_01` (#179) is three hairstyles, 8 images each, in `painterly_v5`
with the framing `hair_on_blue_mannequin_3q`: the bust of
`hair_on_mannequin_3q` in a **bright blue** no hair has, so that colour alone
tells hair from mannequin, and with the hair as long as the style asks. It was
made to compare this with procedural hair, and **procedural hair was chosen**
(docs/DESIGN.md, "Hair and beards"). What it showed, should a mannequin be
keyed by colour again:

- **The prompt works**: the mannequin was blue all over in 24 of 24 images,
  and 22 of them had no blue in the hair either. Two had blue reflections in
  it.
- **The key works**: one threshold, found for each bust, told hair from
  mannequin on all 6 models, with no hints
  (`tools/blender/proto_hair_key.py`).
- **The image doesn't show the back, and the model makes it up**: a loose
  wisp or tuft at the nape, a flat hem. One bust that passed the culling
  (`hair_receding_long_3`) has a torn lattice for the back of its hair in the
  raw model. Look at a raw model from all sides before using it.
- **The cleanup's 0.5% tolerance flattens locks into facets.** At 0.15% and at
  most 24,000 triangles they kept their shape. The tolerance is the kind's
  (`kinds.json`); a batch entry can only change `triangles`.

## Culling criteria

Claude culls each batch's images in the session (step 7 of
[Running a batch](#running-a-batch-from-scratch)), by these criteria.
**They are a work in progress** (#132, #136): a rule is added here when the
owner's triage marks a problem as "already visible in the source image"
([Triaging the models](#triaging-the-models)), so the next culling drops
such an image before it costs a model, and when the owner's audit
([Auditing the culling](#auditing-the-culling)) disagrees with a verdict.
Say in the rule which issue or session it came from.

**Every image** (each rule has a name; a reason names the rule it follows):

- `whole`: exactly one whole object, centred, nothing cut off by the
  frame, and no second object beside it.
- `angle`: the framing's camera angle (below).
- `style`: the style block's palette and look: painted by hand, matte, no
  photographic texture; only the materials the prompt names.
- `background`: a plain, even background, with no ground, shadow, text,
  watermark or frame.
- `prompt`: what the prompt asks for: the right object, its parts, its
  materials.
- `reconstruction`: nothing that a reconstruction from one image tends to
  get wrong:
  - strong perspective (seen from close, its parallel edges converge):
    that made the lean and the squashed depth of #102 and #112;
  - thin parts seen edge-on (a blade, a board, a strap), which come out
    missing or as a sliver;
  - parts hidden behind others, which the model has to guess;
  - a strong shadow cast on the ground (#143, from the owner's triage of
    `test3d_02`): Pixal3D can build it as geometry. The potion bottle's
    became flat plates at its base, and a thin skirt fused to its foot;
    the street lamp's, a made-up iron bracket standing a metre behind it.
    The cleanup drops the plates, and a skirt of the shadow's own grey
    (#144), but nothing else (see [Cast shadows](#cast-shadows)), so drop
    or reroll such an image;
  - see-through material with something inside it (clear glass with a
    liquid in it, #143: the same potion bottle): it reconstructs as an
    opaque shell, and what is inside is lost.
- `best`: of the images that pass, keep the best one or two of each asset
  (two when both are good and differ in a way worth judging in 3D); drop
  the rest, naming the one that was kept.

**Per framing:**

- `prop_3q`: a three-quarter view from slightly above, showing the top and
  two sides; no ground, grass or base under it.
- `weapon_side`: a straight side view, the weapon lying flat and running
  across the image; the whole length in the frame.
- `gear_ghost_3q`: the garment alone, keeping the shape of a male torso; no
  body, arms, mannequin, stand or hanger, and not grown past what the
  prompt names (a breastplate that became a full suit is dropped).
- `hair_on_mannequin_3q`: the hair (or beard) on the bald, pale blue-grey
  bust, turned three-quarters; the whole head and hair in the frame; hair in
  neutral warm greys, at most to the shoulders.
- `hair_on_blue_mannequin_3q` (tried for #179, not in use): the mannequin
  bright blue all over, shaded but never grey; no blue in the hair, neither
  reflections nor glints; the hair whole, to its tips, and not resting on the
  ground.
- `character_apose`: the whole figure, head to feet, in an A-pose, from the
  front.
- `bark_painted` (and the older `bark_flat`): the texture fills the image
  edge to edge, seen straight on, the grain running up and down; painted,
  not a photograph or a render of a trunk; as bright at one side as at the
  other; no object, edge or vignette, and no crack straight across or
  single wide furrow, which repeats as a band or a stripe (#99).
- `leaf_cluster_flat`: one sprig on a single short stem pointing straight
  down, laid flat, with empty background all round it.

### The cull log

`$RPG_ASSET_DATA/<batch>/cull.json`, which Claude writes after looking at
each image, and `cull.py` applies:

```json
{
    "batch": "hair_01",
    "images": {
        "crop_side_part_1": {"verdict": "kept", "reason": "best: whole, centred, clean grey background"},
        "crop_side_part_2": {"verdict": "dropped", "reason": "reconstruction: seen from close, the bust leans"},
        "crop_side_part_3": {"verdict": "dropped", "reason": "best: as good as 1 and 4, but not better"}
    }
}
```

Every image the batch made has an entry: `verdict` `kept` or `dropped`, and
a `reason` that begins with the rule's name. `cull.py` refuses (and moves
nothing) a log that misses an image, names one the batch didn't make, or
has an entry without a verdict or a reason. It moves each dropped PNG into
`culled/` rather than deleting it, so the audit can still see it, and
moves an image back when its verdict became `kept`. It warns about an
asset with no image kept. `--dry-run` prints what it would move. Run it
again after changing the log: it only moves what changed.

### Auditing the culling

After the session, the owner opens `$RPG_ASSET_DATA/<batch>/contact_sheet.html`
(step 7 writes it): every image with its verdict and reason, the dropped
ones dimmed (from `culled/`). Where the owner disagrees, the owner tells
Claude, who adds or changes a rule above. The owner audits **the first
three sessions** after #136, as a starting figure; the owner ends the
audit when satisfied with Claude's culling, and can resume it any time.
An asset that came out wrong because of a wrong verdict is queued again,
like any other ([Adding requests](#adding-requests-in-an-issue)).

## What to rent

| | Needs |
| --- | --- |
| Z-Image Turbo | fits in 16 GB of VRAM (its model card). |
| Pixal3D | about 18 GB at its standard 1536 resolution, 10–12 GB in low-VRAM mode (its README); TRELLIS.2, whose environment it uses, asks for 24 GB. On a 24 GB RTX 4090, the first run (without flash-attn) only fitted at 1024 with `--low-vram`. |
| The environment | PyTorch 2.6 on CUDA 12.4 (TRELLIS.2's `setup.sh`), so a GPU of compute capability 7.x to 9.0, and the CUDA 12 toolkit (`nvcc`) to compile its extensions. |
| Disk | about 59 GB of weights, about 20 GB of environment and build, and the outputs: rent **150 GB**. |

So rent **one RTX 4090 (24 GB)**. A 48 GB card (an **L40S** or **RTX
A6000**) is worth trying, to run Pixal3D at 1536 without `--low-vram`; an
A100 or H100 works too. **Not an RTX 5090 or other 50-series card**: CUDA
12.4 does not support them. On vast.ai:

- **Template image `vastai/pytorch:cuda-12.4.1-auto`.** Its `nvcc` is 12.6,
  a minor mismatch with PyTorch's CUDA 12.4 that PyTorch accepts. It has a
  Miniforge in `/opt/miniforge3` and Node.js in `/opt/nvm`, which
  `setup_instance.sh` uses.
- **Disk: set the slider to 150 GB.** It defaults to 16 GB, which the setup
  fills.
- **Only hosts with ≥ 99% reliability**, and a server CPU (EPYC or Xeon). A
  94.7% host on the first run had faulty memory: hashing the same 3 GB gave
  two different sums, and the compiler crashed at random. Check the memory
  before anything else (`vast_session.py up` does; by hand, step 3).
- A fast download speed: the weights are about 59 GB.

`setup_instance.sh` checks the GPU, `nvcc` and the disk, and stops with the
reason when one is wrong.

### Time and cost

The figures, per step, and the GPU price range are in
`tools/asset_pipeline/timings.json`, and `asset_queue.py estimate` turns
them into the time the laptop stays on, the GPU hours and the cost of the
queue's next session; recorded sessions correct them. See
[Estimating a session](#estimating-a-session). (The first run, a smaller
test on an RTX 4090, cost about $2.20.) Destroy the instance as soon as the
models are home: a stopped instance still bills its disk.

## Unattended sessions

`vast_session.py` lets Claude run a whole session without the owner at the
conversation: it rents the instance, checks it, and destroys it, **only
within a budget and a maximum duration the owner approved for that
session** (CLAUDE.md), e.g. "sampler_07 plus its 3D, max $5, max 4 h". It
runs on your machine, through vast.ai's CLI.

```sh
python3 tools/asset_pipeline/vast_session.py up --budget 5 --max-hours 4
python3 tools/asset_pipeline/vast_session.py status
python3 tools/asset_pipeline/vast_session.py down
```

### The guard rails

1. **A budget and a duration per session.** `up` refuses to run without
   both `--budget` and `--max-hours`. The price cap is budget ÷ hours, and
   each offer's estimate (its price an hour, disk included, times the hours
   left, plus downloading 80 GB and uploading 10 GB at its bandwidth
   prices) must fit what is left of the budget. Machines that failed their
   checks count against it.
2. **A dead-man switch on the instance.** The instance is rented with
   `deadman.sh` in its on-start command, so it is armed from the first boot.
   At the session's deadline (the start of `up` + `--max-hours`) it destroys
   the instance itself, whatever happened to the session here (a crash, the
   laptop asleep, the network gone). It uses the per-instance key vast.ai
   puts in every container (`CONTAINER_API_KEY`, for `CONTAINER_ID`), and
   retries every minute until the instance is gone. vast.ai's docs show that
   key running `vastai destroy instance $CONTAINER_ID`; the owner's live run
   (#86) confirms it. If destroying is ever refused, the switch also
   **stops** the instance after three tries: a stopped instance still bills
   its disk, so `status` warns about stopped instances, and `down` destroys
   them.
3. **Destroy on every exit.** `up` destroys what it rented after a failed
   machine check, on any failure, on an error in the tool itself, and on
   Ctrl-C, SIGTERM or SIGHUP. After the work, `down` destroys every
   instance labelled `rpg-asset-pipeline` and waits until vast.ai no longer
   lists them; it is safe to run again.

   **A destroy never fails silently** (#157). Every destroy, `down`'s and
   each of `up`'s, is `vastai destroy instance ID -y`: from CLI 1.14.0 on,
   `destroy instance` asks "Are you sure …? [y/N]" without `-y`, and since
   the tool gives the CLI no stdin, the prompt reads EOF, prints
   "Aborted." and exits 0 having destroyed nothing (in #153 that left an
   instance billing). Then it **checks**: it asks again up to 3 times
   within 3 minutes, until `vastai show instances` no longer lists the
   instance (an answer that isn't a list of instances proves nothing, and
   counts as still there). If it is still listed, the command fails
   (`down` and `up` exit non-zero, and `up` rents no next machine) and
   says `ERROR: NOT DESTROYED`, with the ids, and the session's state
   still names the instance. A CLI that asks to confirm in spite of `-y`
   (an "Aborted." or a `[y/N]` in a destroy's output) fails it at once.
   When you see `NOT DESTROYED`: run `vastai destroy instance ID -y` by
   hand at once, check with `vast_session.py status` and the vast.ai
   console, and file a bug. After a `vastai` upgrade, check `vastai
   destroy instance --help` still lists `-y`. (The dead-man switch doesn't
   use the CLI: it calls vast.ai's API from the instance, so no prompt
   reaches it.)
4. **Machine checks before setup** (`instance_check.sh`, `memcheck.sh`):
   the GPU is the model that was rented (an offer can disagree with what is
   attached), with ≥ 23 GB of VRAM and compute capability 7.x–9.0; `nvcc`
   is there; ≥ 150 GB free (it rents 170 GB, as the image takes some); and
   the same 3 GB of random data hashes alike 5 times. A machine that fails
   is destroyed and the next offer tried, at most 3 machines, within the
   budget. `up` also checks the dead-man switch is armed, and destroys an
   instance whose switch is not.
5. **The vast.ai credit is the final cap.** Keep the prepaid credit modest
   (a few sessions' worth) and automatic top-up off, so no bug can spend
   more than what is in the account. The console can't be trusted to have
   it off by default: in the live run (#86, #105) it showed "Enabled but not
   configured", and it charged the card when the balance fell below $0. To
   check it is off: Billing → the auto-top-up (auto-billing) setting must
   read **Disabled**, not "Enabled" in any form; switch it off if not, and
   check again after a reload.
6. **A credit floor.** Before searching any offer, `up` reads the
   account's credit (`vastai show user`) and refuses, renting nothing, when
   the credit can't be read, is below **$5** (`--min-credit USD` changes
   the floor, never below 0), or is below the session's `--budget`. It says
   what is there and what is needed: ask the owner to top up; Claude never
   tops up itself. The reason: with top-up off, **an empty balance stops
   instances but doesn't destroy them**, and their disk keeps billing,
   pushing the balance negative. A session that runs the credit dry stops
   mid-batch, losing the work in progress, and leaves a stopped instance
   that bills on, which the dead-man switch may not manage to destroy once
   the account is empty (`status` warns about stopped instances; `down`
   destroys them).

What `up` searches for: a GPU on the list (RTX 4090, L40S, RTX A6000, A100,
H100; never a 50-series card), one GPU, reliability ≥ 0.99, a verified host,
download ≥ 1 Gb/s and 170 GB of disk, with the image
`vastai/pytorch:cuda-12.4.1-auto` and SSH. `--dry-run` prints the filters,
the price cap, the credit floor, the steps and the dead-man switch's on-start command, without
the CLI, a key or money. On success `up` prints the SSH host and port;
`setup_instance.sh` and the rest of [Running a batch](#running-a-batch-from-scratch)
follow as usual, from step 4.

The session's state (instance id, address, deadline, budget; never the key)
is in `~/.cache/rpg-asset-pipeline/vast_session/`.

### The API key

The key stays on your machine only, in vast.ai's CLI config: **never in the
repo, a log or the conversation**. `vast_session.py` never reads it; it only
checks that one is configured, and runs `vastai`, which reads it. Once:

1. **Install the CLI**: `pipx install vastai` (or `pip install --user
   vastai`).
2. **Create a restricted key** in the console: Account → Keys → "Create
   API Key". The dialog makes restricted keys directly (as of the live run,
   2026-12-15): tick **User → Read**, **Instances → Read** and **Write**,
   and **Miscellaneous**; leave **Billing** off and 2FA off. That key can
   search offers, rent, read and destroy instances, and read the account
   (User → Read alone is enough for `status` to show the credit, and for
   `up`'s credit floor), but not move credit or change keys. Copy it and go
   to step 4.
3. **Fallback, if the dialog only offers full-access keys**: create a
   full-access key, and make the restricted key from it. Save this as
   `perms.json`:

   ```json
   {"api": {"misc": {}, "user_read": {}, "instance_read": {}, "instance_write": {}}}
   ```

   then paste the full key at the prompt (it stays out of your shell
   history), create the restricted key and copy what it prints:

   ```sh
   read -rs VAST_API_KEY && export VAST_API_KEY
   vastai create api-key --name rpg-sessions --permission_file perms.json
   unset VAST_API_KEY
   ```

4. **Store the restricted key** where the CLI reads it, without it landing
   in your history: run this, paste the key, press Enter, then Ctrl-D:

   ```sh
   mkdir -p ~/.config/vastai && install -m 600 /dev/stdin ~/.config/vastai/vast_api_key
   ```

   (or set `VAST_API_KEY` in your environment instead). Check it with
   `vastai show user`.
5. **Delete the full-access key** in Account → Keys, if you made one
   (step 3).
6. **Billing**: keep the credit modest and automatic top-up off (guard
   rails 5 and 6).

Your SSH key must be in Account → SSH Keys, as for renting by hand: `up`
reaches the instance with `ssh`.

### Checking the dead-man switch

`up` checks it before it reports the instance ready. To check it on a live
instance yourself (`HOST` and `PORT` from `up` or `status`):

```sh
ssh -p PORT root@HOST 'cat /root/rpg-deadman.log; grep -qa deadman "/proc/$(cat /root/rpg-deadman.pid)/cmdline" && echo alive'
```

The log says `armed: destroys instance ID at <time> UTC` and the check
prints `alive`. At the deadline the log gains `deadline reached` and
`destroy, try 1: HTTP 200`, and the instance disappears from the console.

### The first live run

Run once by the owner (#86), to see the whole chain work, `down` **not**
called:

```sh
python3 tools/asset_pipeline/vast_session.py up --budget 1 --max-hours 0.25
python3 tools/asset_pipeline/vast_session.py status     # note the deadline
# wait until 2 minutes past the deadline, then:
python3 tools/asset_pipeline/vast_session.py status     # "no session instance is running"
```

and confirm in the vast.ai console (Instances) that the instance is gone,
destroyed, not stopped. If it is only stopped, the per-instance key can't
destroy: record that here, and destroy it with `vast_session.py down`. (If
the host takes most of the 15 minutes to pull the image, the switch may
destroy the instance before `up` reports it ready; that still shows the
switch works, but run it again with `--max-hours 0.35` to see the checks
pass too.)

## The setup

`setup_instance.sh` runs these steps; each prints what it does.

1. **conda.** A Miniforge (conda-forge) in `/opt/miniforge3` or
   `/workspace/miniforge3`, else the `conda` on `PATH`, else it installs
   Miniforge in `/workspace/miniforge3`. It never installs Anaconda's
   Miniconda.
2. **TRELLIS.2** and its conda env `trellis2` (PyTorch 2.6, CUDA 12.4).
3. **The compiled extensions** (natten, cumesh, o_voxel, nvdiffrast,
   nvdiffrec_render, flex_gemm): compiled (about 45 min), or unpacked from
   an [extensions archive](#the-extensions-archive).
4. **flash-attn**, from its prebuilt wheel for torch 2.6, CUDA 12 and Python
   3.10, else built without build isolation (with it, the build can't see
   torch).
5. **Pixal3D**, from a copy of its `requirements.txt`
   (`/workspace/pixal3d-requirements-rpg.txt`) with MoGe pinned to a commit
   and trimesh 4.11.5 instead of 4.10.1, which MoGe 3 can't use; and
   einops, which BiRefNet's code needs. The Pixal3D checkout itself is not
   changed.
6. **gltf-transform**, which `images_to_3d.py` compresses the models with,
   run by the Node.js on `PATH` or in `/opt/nvm` (else one it installs with
   conda), through the wrapper `/workspace/bin/gltf-transform`.
7. **The models' weights.**

Each finished step leaves a marker in `/workspace/.rpg_setup/`, holding the
versions it installed, so **a rerun skips what is done** and redoes a step
whose pinned versions changed. Delete a marker to redo its step; redoing
step 2 rebuilds the env, so it redoes 3 to 5 as well. `--dry-run` shows
which steps a rerun would skip.

### The extensions archive

Compiling the extensions is most of the setup's time, but they are only
124 MB (12 MB compressed). An archive of them, built on one instance, lets
the next skip the compile:

```sh
scp -P PORT ~/.cache/rpg-asset-pipeline/trellis2-ext-sm89.tar.zst root@HOST:/workspace/
# then, on the instance:
tools/asset_pipeline/setup_instance.sh --extensions-archive /workspace/trellis2-ext-sm89.tar.zst
```

It unpacks them into the env's site-packages and checks that they load. The
archive's name says the compute capability it was built for (`sm89`: an RTX
4090 or L40S). On any other GPU (an A6000 is `sm86`), or when they don't
load, the setup compiles them as usual. `vast_session.py up` rents the
cheapest GPU on the list, which need not be `sm89`: the session of
2026-12-20 got an A100 (`sm80`), and compiling took the whole setup to about
21 min on its 256 cores. Images need none of the extensions, so meanwhile
they can be made in an environment of their own (Python 3.10, with the
torch, diffusers and transformers versions the setup pins), as that session
did.

The one on the owner's machine was built on 2026-12-14 (sha256
`8f168967429a01bdb342cd74ac683b1033cd88f10f1b42601aad72c8cace6d40`). To
build one for another GPU, after a setup that compiled them:

```sh
source /workspace/rpg_env.sh
cd "$(python -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')"
tar -cf - natten natten-*.dist-info cumesh cumesh-*.dist-info o_voxel o_voxel-*.dist-info \
    nvdiffrast nvdiffrast-*.dist-info _nvdiffrast_c.*.so nvdiffrec_render nvdiffrec_render-*.dist-info \
    flex_gemm flex_gemm-*.dist-info | zstd -19 -o /workspace/trellis2-ext-sm86.tar.zst
```

(with `sm86` replaced by the GPU's compute capability, without the dot:
`nvidia-smi --query-gpu=compute_cap --format=csv,noheader`), and fetch it
home to `~/.cache/rpg-asset-pipeline/`.

### Checking a new setup

The fixture batch `two_images` (one prop, two variants) is the quickest
check that an instance works end to end: two images, then two compressed
models.

```sh
source /workspace/rpg_env.sh
cd /workspace/rpg
python tools/asset_pipeline/generate_images.py tests/fixtures/asset_batches/two_images.json
python tools/asset_pipeline/images_to_3d.py tests/fixtures/asset_batches/two_images.json --low-vram --resolution 1024
ls -l "$RPG_ASSET_DATA/two_images/models_raw/" "$RPG_ASSET_DATA/two_images/models/"
```

## Running a batch, from scratch

What you need: a vast.ai account with credit, and an SSH key added to it
(Account → SSH Keys); for an unattended session, also
[the API key](#the-api-key). No other account or key: every model the pipeline
downloads is public and ungated, so no Hugging Face token is needed.
`HOST` and `PORT` below are the instance's SSH address and port, from its
"Connect" button. Set `RPG_ASSET_DATA` on your machine first
([The data directory](#the-data-directory)).

1. **Check the batch** on your machine (see the dry runs above).
2. **Rent the instance** ([What to rent](#what-to-rent)), and connect:
   `ssh -p PORT root@HOST`. Unattended, within an approved budget,
   `vast_session.py up --budget USD --max-hours H` does steps 2 and 3 and
   prints `HOST` and `PORT` ([Unattended sessions](#unattended-sessions)).
3. **Check its memory**: hash the same 3 GB three times; the sums must
   match. If they don't, destroy the instance and rent another.

   ```sh
   head -c 3G /dev/urandom > /workspace/memcheck && for i in 1 2 3; do sha256sum /workspace/memcheck; done; rm /workspace/memcheck
   ```

4. **Set it up**, on the instance (with an
   [extensions archive](#the-extensions-archive), copy it up first and add
   `--extensions-archive /workspace/trellis2-ext-sm89.tar.zst`):

   ```sh
   cd /workspace
   git clone https://github.com/yvanvds/rpg.git
   cd rpg
   tools/asset_pipeline/setup_instance.sh
   ```

   It ends with "ready" and the next commands. It is safe to run again
   after a failure: it skips the steps that are done.
5. **Make the images**, on the instance (in every new shell there, `source
   /workspace/rpg_env.sh` first):

   ```sh
   source /workspace/rpg_env.sh
   cd /workspace/rpg
   python tools/asset_pipeline/generate_images.py asset_batches/hair_01.json
   ```

6. **Fetch them home**, on your machine:

   ```sh
   rsync -avz -e "ssh -p PORT" root@HOST:/workspace/runs/hair_01/ "$RPG_ASSET_DATA/hair_01/"
   ```

7. **Cull** (Claude, in the session; the instance bills meanwhile, so don't
   wait for the owner):
   - read each fetched image, `$RPG_ASSET_DATA/hair_01/<id>_<n>.png`, by
     the [culling criteria](#culling-criteria);
   - write `$RPG_ASSET_DATA/hair_01/cull.json`, a verdict and a reason
     for every image ([The cull log](#the-cull-log));
   - apply it, and write the contact sheet for the owner's audit:

     ```sh
     python3 tools/asset_pipeline/cull.py asset_batches/hair_01.json --dry-run
     python3 tools/asset_pipeline/cull.py asset_batches/hair_01.json
     python3 tools/asset_pipeline/contact_sheet.py asset_batches/hair_01.json
     ```

   - go on with step 8. An asset `cull.py` warns about (no image kept) is
     not made this session; queue it again for the next one:
     `asset_queue.py add --replaces hair_01/<id>`, with a new `--prompt`
     (a reprompt) when every variant failed the same way
     ([Adding requests](#adding-requests-in-an-issue)).
8. **Send the cull back**: this deletes, on the instance, the PNGs
   `cull.py` moved into `culled/`, and nothing else (`culled/` stays home,
   for the audit):

   ```sh
   rsync -avz --delete --include='*.png' --exclude='*' -e "ssh -p PORT" "$RPG_ASSET_DATA/hair_01/" root@HOST:/workspace/runs/hair_01/
   ```

9. **Make the models**, on the instance:

   ```sh
   source /workspace/rpg_env.sh
   cd /workspace/rpg
   python tools/asset_pipeline/images_to_3d.py asset_batches/hair_01.json --low-vram --resolution 1024
   ```

   On a 24 GB card, start with `--low-vram --resolution 1024`, which is what
   fitted on the first run (that was before flash-attn installed; try 1536
   without `--low-vram` on one image first, and note here whether it fits).
   On a 48 GB card, try the defaults. If `flash_attn` fails, prefix the
   command with `ATTN_BACKEND=sdpa`.

   Each model is written raw to `models_raw/`, then Draco-compressed into
   `models/`. **An image that fails** (dense foliage ran out of memory even
   at 1024 with `--low-vram`) does not stop the batch: the run lists the
   failed images at the end and exits with status 1. Run it again to retry
   only those, with other settings, or give them up.
10. **Fetch the compressed models**, on your machine (only `models/`, about
    8 MB each, and the manifest; the raw models stay on the instance), then
    **destroy the instance** in the vast.ai console (unattended:
    `vast_session.py down`):

    ```sh
    rsync -avz -e "ssh -p PORT" root@HOST:/workspace/runs/hair_01/models/ "$RPG_ASSET_DATA/hair_01/models/"
    rsync -avz -e "ssh -p PORT" root@HOST:/workspace/runs/hair_01/manifest.json "$RPG_ASSET_DATA/hair_01/"
    ```

    Their textures are WebP (`EXT_texture_webp`), which Blender reads but
    some viewers (F3D) don't.

11. **Try the cleanup on one model** before cleaning the batch, and look at
    it:

    ```sh
    tools/blender/run.sh tools/blender/cleanup_generated.py --batch asset_batches/hair_01.json --only hair_crop_side_part_1 --out /tmp/hair_check
    xvfb-run -a godot --path . -s tools/render_cleanup_review.gd -- /tmp/hair_check
    ```

    Open `/tmp/hair_check/review/hair_crop_side_part_1_review.png`: on the
    left the model must face you, upright; on the right it is seen like the
    framing's image. The cleanup turns the model on its own (see
    [Orientation](#orientation)); if a framing's models still come out
    turned, `--yaw-offset DEG` turns them all further, and the fix belongs
    in the framing (`view_yaw_deg`, `view_pitch_deg`) or in
    `cleanup_generated.py`, in the same change that commits the batch.
12. **Clean the batch up**, on your machine:

    ```sh
    tools/blender/run.sh tools/blender/cleanup_generated.py --batch asset_batches/hair_01.json
    xvfb-run -a godot --path . -s tools/render_cleanup_review.gd -- assets/generated/hair_01 --out /tmp/hair_01_review
    ```

    It writes `assets/generated/hair_01/<id>_<n>.glb`,
    `<id>_<n>_albedo.png`, `<id>_<n>_normal.png` and
    `<id>_<n>_condition.png` and lists each as a draft in
    `tools/asset_manifest.json`, with its provenance; the kept images must
    be in `$RPG_ASSET_DATA/hair_01/` for that (or name their directory with
    `--images`). It goes on past a model it can't clean up, and lists the
    failures and the models that need a foliage approach at the end (see
    [The cleanup](#the-cleanup)). Look at every review render before
    approving an asset. Committing them, with a `CREDITS.md` row for the
    batch (made for this project, CC0), is the issue that uses the batch
    (#43 for `hair_01`).

## Tree textures

Trees and bushes are procedural ([Design: Trees and foliage](DESIGN.md#trees-and-foliage),
#92): Cosmo Tree Gen builds the trunk, branches and leaf cards from a species
file in `data/trees/`. The pipeline makes only their **textures**, which
image models do well (#99). Two kinds make a texture, not a model
(`"makes": "texture"` in `kinds.json`), and their images never go through
`images_to_3d.py` or the cleanup:

| Kind | Framing | Finish | Size |
| --- | --- | --- | --- |
| `bark` | `bark_painted`: a flat, hand-painted pattern filling the image, the ridges running up and down | **tile**: seamless both ways | 1024 × 1024 |
| `leaf_cluster` | `leaf_cluster_flat`: exactly one sprig on a single short stem, laid flat, the stem pointing down, on a plain light grey background | **cut out**: background removed, trimmed, the stem at the bottom centre | 512 on the longer side |

They take the style block **`painterly_texture_v1`**, the look of
`painterly_v5` without its talk of a 3D game asset and an object, which a
flat texture is not. A batch entry of a texture kind can't take `size_m` or
`triangles`.

What the first session found (2026-12-20, `asset_batches/trees_01.json`,
the oak's bark and leaves, each in both styles on the same seeds):

- **The style block hardly matters; the framing does.** Each seed gave
  nearly the same image in `painterly_texture_v1` and in `painterly_v5`.
  Use `painterly_texture_v1`. The repo keeps only that pair: the owner saw
  no difference, so the `painterly_v5` one was removed (#200). Give
  `finish_textures.py` an `--only` for this batch, or it makes them again.
- **`leaf_cluster_flat` worked at once**: 8 of 8 sprigs whole, painted,
  with the stem pointing down. Most threw a soft shadow on the background
  in spite of the lighting text; BiRefNet's matte leaves it out. Half had
  three or four leaves where the prompt asked for five to seven: those make
  a sparse card.
- **`bark_flat` failed**: 8 of 8 were a lit 3D render of a real trunk,
  darker at one side. It is kept only for the batch that used it.
- **`bark_painted` took three wordings.** Asking for a flat gouache
  painting alone gave smooth planks; ridges that "fork and join" became
  branches; many small plates, "with no trunk, no branches", gave bark. The
  prompt must say how the bark is broken up ("narrow, uneven upright
  ridges, each ridge split into rough blocks") and name **muted** colours
  ("warm brown" came out orange).

`finish_textures.py` finishes each kept image, on your own machine
(Pillow and NumPy):

- **Tile** (bark): scaled to 1024, then blended with itself turned half a
  tile round, first across, then up, over a band of a quarter of its side
  at each edge (`tile_blend`). Each edge then meets its opposite, and the
  middle half stays as painted. Where the band crosses an uneven grain,
  the blend can show as a faint double ridge: check the tiled bark on the
  trunk (below), and prefer images whose grain runs straight. Drop an image
  with a crack straight across it: it repeats up the trunk as a band.
- **Cut out** (leaf clusters): the background removed with the image's
  **matte**, `mattes/<id>_<n>.png`, which `cut_out.py` makes on the GPU
  instance with BiRefNet (MIT; the weights `setup_instance.sh` downloads).
  Then trimmed to the leaves (alpha 0.5 and up, as the foliage shader cuts
  them) with 4 px of space at the top and sides (`margin_px`), widened so
  the **stem** (the middle of the bottom rows) sits at the centre of the
  bottom edge, where the card is pinned to its branch, and scaled so its
  longer side is 512 (both sides a multiple of 4). The card's shape follows
  the texture's aspect (`tools/generate_trees.gd`). A leaf cluster that
  touches the image's top or sides gets a warning: it may be cut off. With
  a plain, even background, `--matte key` (here) or `cut_out.py --method
  key` keys its colour out instead, without a GPU; use it to try the step
  on stand-in images.

Each texture is written to `assets/generated/<batch>/<id>_<n>.png` with an
`.import` file that gives it mipmaps (a leaf cluster's keep their alpha-test
coverage, so the crown doesn't thin out with distance), and listed as a
draft in `tools/asset_manifest.json` with its [provenance](#provenance)
(and, for a cut-out, the matte's method). `--only ID_N`, `--all` and
`--force` work as in every asset tool; `--dest DIR` writes elsewhere and
touches no manifest.

### Making the oak's textures

With the owner, on a rented GPU ([What to rent](#what-to-rent); a texture
batch needs no Pixal3D, but the setup is the same). Steps 1 to 8 of
[Running a batch](#running-a-batch-from-scratch), with `trees_01`. Then:

1. **Cut the leaves out**, on the instance (after the cull is sent back):

   ```sh
   source /workspace/rpg_env.sh
   cd /workspace/rpg
   python tools/asset_pipeline/cut_out.py asset_batches/trees_01.json
   ```

2. **Fetch the mattes**, on your machine, then destroy the instance:

   ```sh
   rsync -avz -e "ssh -p PORT" root@HOST:/workspace/runs/trees_01/mattes/ "$RPG_ASSET_DATA/trees_01/mattes/"
   rsync -avz -e "ssh -p PORT" root@HOST:/workspace/runs/trees_01/manifest.json "$RPG_ASSET_DATA/trees_01/"
   ```

3. **Finish the textures**, on your machine:

   ```sh
   python3 tools/asset_pipeline/finish_textures.py asset_batches/trees_01.json
   godot --headless --import
   ```

4. **Point the oak at them.** Make `assets/trees/oak_bark.tres` and
   `assets/trees/oak_leaves.tres`, copies of `bark.tres` and `leaves.tres`
   (the berry bush keeps those) whose `albedo_texture` is the kept bark and
   leaf cluster (`res://assets/generated/trees_01/oak_bark_painted_<n>.png`,
   and likewise the leaves), and list them under `hand_made` in
   `tools/asset_manifest.json`. In `data/trees/oak.json`, set
   `bark_material` and `leaf_material` to them, and `texel_density` (bark
   pixels per metre: the generator repeats the bark every width ÷
   `texel_density` metres) so one tile covers about as much bark as the
   image shows: about 1024 for a metre of bark.
5. **Rebuild and review the oak**:

   ```sh
   godot --headless -s tools/generate_trees.gd -- --only oak
   godot --headless --import
   xvfb-run -a godot --path . -s tools/render_tree_review.gd -- --only oak --lods --out /tmp/oak_review
   ```

   Open `/tmp/oak_review/oak_review.png`. Look for: a seam or a double
   ridge where the bark tiles round and up the trunk; the bark's scale
   against the base body; leaf cards with a grey fringe, a cut-off leaf or
   a stem that floats off its branch; the crown's light bands. Look at the trunk
   from behind too: the grain must run straight up it, with no V or seam
   (#197). Commit the kept textures, the materials and the oak with a `CREDITS.md` row for the
   batch (made for this project, CC0).

## The cleanup

`cleanup_generated.py` runs **one Blender process (a worker) per raw
model**. A worker that crashes, uses more than `--max-memory` GB (default:
half the machine's memory, at most 16) or runs longer than `--timeout`
minutes (default 30) is stopped. The run goes on with the next model and
lists the failures at the end; it then exits 1. It reads raw models
whether they are Draco-compressed or not. A model takes 15–60 s and 2–4.5 GB.
`--report FILE` also writes each model's result as JSON; the same is kept
beside the assets in `cleanup_report.json`, for the triage app (see
[Triaging the models](#triaging-the-models)).

Each worker:

1. **joins and welds** the model's meshes and **turns it** to face −Y
   (Blender's front; glTF's and Godot's +Z), upright (see
   [Orientation](#orientation)). A **cast shadow** that the model built as
   flat plates at its base, or as a thin skirt of the shadow's grey fused
   to its foot, is deleted, and the model turned again without it (see
   [Cast shadows](#cast-shadows));
2. **scales** it so its longest side is the asset's `size_m` (1 unit = 1 m)
   and puts the origin at the base or centre of its bounding box (by kind).
   A model of a boxy kind (`furniture`, `container`) with clear walls is
   then **squared up**: its walls made upright and parallel, its top level
   (see [Squaring up](#squaring-up)). A model of a round kind (`vessel`)
   whose slices are oval the same way is **rounded up** (see
   [Rounding up](#rounding-up));
3. **remeshes** it into a clean, closed **shell** (a voxel remesh, 256
   voxels across its longest side). That closes the raw model's holes and
   drops its hidden insides. It then drops the floating **fragments**:
   pieces under 1% of the main piece's area. When the fragments are 4% of
   the area or more, and still 1% or more in a remesh twice as fine, the
   model is **foliage** (see [Foliage](#foliage)).
   Every remesh **thickens** the model's thin sheets first (see
   [Thin sheets](#thin-sheets));
4. **simplifies** the shell to the fewest triangles that stay within the
   kind's error tolerance of it (**LOD0**; see [Budgets](#budgets));
5. **unwraps** LOD0 and **bakes** onto it (see [Textures](#textures)): the
   albedo, a normal map and the condition mask;
6. simplifies LOD0 further into **LOD1** and **LOD2**, sharing its texture
   (from a coarser shell when LOD0's tiny tunnels stop that; see
   [Budgets](#budgets));
7. **writes** `<id>_<n>.glb`, with the meshes `<id>_<n>_LOD0`, `_LOD1` and
   `_LOD2`, and beside it its three textures as PNGs, each once:
   `<id>_<n>_albedo.png` and `<id>_<n>_normal.png`, which the `.glb`'s
   material references by URI, and `<id>_<n>_condition.png` (see
   [Textures](#textures)). It lists all four in
   `tools/asset_manifest.json` as drafts, with their
   [provenance](#provenance).

### Budgets

A model gets as few triangles as keep it close to its shell, not a fixed
number:

- **LOD0** is the simplest version of the shell whose **error** is within
  the kind's `tolerance`. The error is the 99th percentile of the distance
  between the two surfaces, both ways (20,000 points on each), as a share
  of the model's size (its longest side).
- The kind's `triangles` is only a **ceiling**. A batch entry can give its
  own (`"triangles": 800` for a crate that should stay simple, or more for
  a showpiece). A model that isn't within its tolerance even at its
  ceiling gets LOD0 at the ceiling, and the cleanup says how far off it is
  ("over its tolerance").
- **LOD1** and **LOD2** are LOD0 simplified to its `lod_ratios` (½ and ¼;
  a creature's 0.4 and 0.15), but never past their own looser tolerance,
  2 × LOD0's over their ratio (LOD1 4×, LOD2 8×), as they are seen from
  farther away.
- A model with many **tiny tunnels** (the gaps between planks, the slits
  round staves and legs, left open by the 256-voxel remesh) can't be
  collapsed past a point: an edge collapse can't remove a tunnel, and
  close to that point the mesh breaks up. When that stops a LOD over 1.1 ×
  its target, the LOD is made from a **coarser shell** instead (192, 160,
  128, 96, then 64 voxels; the finest that gets it to its target within
  its tolerance), whose tunnels have closed. LOD0's UVs are **carried
  over** onto it, so it still shares LOD0's albedo, normal map and
  condition mask: each of its faces goes onto the UV island of LOD0's
  nearest face, and each corner takes the UV of the nearest point of that
  island. A face that spans islands of LOD0 is squeezed onto one, which can
  show as a streak up close but not from as far as a LOD is seen. The
  report says which shell a LOD came from ("LOD2: 856 (from the 192-voxel
  shell)"; #93). When no coarser shell gets closer (thin cloth perforates
  in a coarse shell, as the ghost tunic's does), the LOD stays short of its
  ratio and the report says so ("its tolerance stops it short of N").
- When the shell can't be simplified down to the ceiling at all (its tiny
  tunnels stop the collapse), LOD0 comes from a coarser shell (128, then
  64 voxels) whose tunnels have closed. Its error is still measured against
  the fine shell.

| Kind | LOD0 ceiling | Tolerance | Texture | Default size |
| --- | --- | --- | --- | --- |
| hair | 12,000 (with the bust) | 0.5% | 1024 | 0.45 m |
| beard | 8,000 (with the bust) | 0.5% | 1024 | 0.45 m |
| prop | 4,000 | 0.5% | 1024 | 1.0 m |
| furniture, container (squared up) | 4,000 | 0.5% | 1024 | 1.0 m |
| vessel (rounded up) | 4,000 | 0.5% | 1024 | 1.0 m |
| weapon | 3,000 | 0.5% | 1024 | 1.0 m |
| gear | 8,000 | 0.5% | 2048 | 0.6 m |
| creature | 20,000 | 0.5% | 2048 | 1.5 m |

### Thin sheets

A voxel remesh keeps a part only where the centres of its voxels fall
inside it. Pixal3D models some flat parts as **thin sheets**, two faces
closer together than a voxel: the test set crate's floor is a board 2.3 mm
thick, under the 256-voxel shell's 3.1 mm. Such a sheet survived only in
stripes, as it runs at a slant to the voxels' grid, and LOD0 had holes
there, through which the board under the floor showed as diagonal streaks
(#111).

So every remesh (the shell, the coarser shells, the edges' shell of the
condition mask) first moves each vertex of the raw model 0.6 voxels out
along its normal, which makes every sheet over a voxel thick, and then
moves each vertex of the shell 0.6 voxels back in. The shell keeps the
model's size and shape, but gaps narrower than about 1.2 voxels close: the
slits between planks. The albedo, baked from the raw model, still paints
them, and the shell has fewer tiny tunnels (see [Budgets](#budgets)), so
it simplifies further: the test set's table cleans up in a quarter of the
triangles, and its LODs no longer need a coarser shell.

Only the **foliage** test remeshes the model as it is: thickened, thin
leaves and twigs would hold together instead of breaking off, and the
oak's 5.1% of fragments would drop to 0.6%. A ghost garment's cloth
breaks up there too, so the test looks again, twice as fine, before it
calls a model foliage (see [Thin gear](#thin-gear)).

### Cast shadows

When the image has a shadow cast on the ground, Pixal3D can build it as
geometry (#143). In the test set's potion bottle it became flat plates on
the ground beside the bottle, apart from it: three, 0.7 mm thick, together
7% of its area. A plate is a separate piece of the 256-voxel shell (not
the main piece, and not a fragment) that

- lies wholly in the bottom 8% of the model's height,
- is at least 4 times as wide as it is high, and
- carries nothing: the pieces that rise out of that layer from above the
  plate's top reach into under 10% of its footprint (in cells, 24 across
  it), within 8% of the height above it. A piece that stands on the ground
  beside it, as the model stands by its shadow, never counts.

So a second piece that stands up is kept (the test set's boots and gloves,
which are pairs), and so is a flat base board that something stands on.
Each connected part of the raw model at least half of whose vertices lie
nearer to a plate than to the rest of the shell is deleted (so a plate
goes whole, even where the shell joined its edge to the model), and the
model is turned and scaled again without the plates: they can't skew its
front or its size (a long shadow can be its longest side). Moved, the
model falls differently on the voxels' grid, and a plate that touched it
can come apart: the bottle's third came apart only then. So the shell is
looked at again, up to three times. The report's `shadows` gives how many
shadows were dropped (`dropped`, of which `fused` were skirts, below) and
their share of the area; the triage app shows it.

#### Shadows fused to the foot

Part of a shadow can also be fused into the model's own raw part (#144).
After its plates had gone, the bottle's outer raw part still had a thin
skirt at its foot: dark grey flaps 2 to 3 cm out from the foot, on two
sides, under 6 mm off the ground. Its shape can't tell it from a real
flared foot: the bottle's belly overhangs it, so it doesn't stick out of
the outline above. Its colour can. The cleanup looks at the 256-voxel shell
in columns a voxel square, in the bottom 8% of the model's height. A column
is a **skirt column** when the lowest solid in it

- is part of the shell's main piece (a separate piece is a plate, or is
  kept, as above),
- is a sheet at most 2.5 voxels thick, with nothing over it for 4 voxels:
  a foot, a plinth or a leg is solid, and the floor of a hollow foot isn't
  on the ground, and
- has the shadow's colour: the raw model's albedo on the face nearest to
  the sheet's top is under 0.6 of the model's median luminance (by area),
  under 0.3 saturated, and its blue is at least its red. The test set's
  shadows are a cool grey; the dark wood, leather and roots at a model's
  base are warm.

Each patch of skirt columns (touching at their sides or corners) of at
least 16 columns is a shadow. The raw model's faces whose every corner
lies in its columns or the next ones, from a voxel under the sheet to a
voxel over it, are deleted: a face that reaches further, into a plinth the
shadow runs into, stays. So is each part of the rest that this leaves
loose: one a deleted face touched that lies wholly under the highest
sheet (a voxel over it), as the far edge of a sheet can, where the shell's
last column fell short of it; left, it would skew the model's size and
origin. The model is then turned and looked at again, as for the plates;
a later look finds only what the first left of a skirt, so the report
counts the most skirts one look found.

On the test set it holds: of the 35 models, only the bottle has skirt
columns (its skirt 0.37 to 0.51 of its median luminance, 0.11 to 0.2
saturated, its blue 0.03 to 0.05 over its red). The closest others are
the street lamp's made-up bracket (as dark and grey, against the lamp's
dark iron, but a separate piece) and the oak's roots (as dark, but warm).
No real base comes near: the anvil's stump, the lamp's plinth, the
barrel's and the bed's feet are solid, or not that dark, or warm. The
bottle now cleans up without its flaps (`shadows`: 4 dropped, 2 of them
fused, 6.7% of the area; the third plate, under its belly, now goes with
a skirt on the first look), its size as before. A look takes about 2 s
at most.

What a skirt rule can't tell apart is a thin sheet of a cool, dark grey on
the ground that is part of the model: a slate rim round a white statue's
foot, say, would be dropped. A plinth of that grey stays, as it is solid
(the sample `--shape skirt`, below). A shadow built as something else (the
street lamp's made-up bracket) stays too: such an image is culled (see
[Culling criteria](#culling-criteria)). Whether a framing's "no shadow" in
the prompt would keep the shadow out of the images is untested (it needs
a GPU session), so it is left to the culling.

### Orientation

Pixal3D's model faces the camera that took the image, which is at +Y in
Blender. The framing has turned the subject `view_yaw_deg` from facing the
camera, and the camera looks down on it by `view_pitch_deg` (in
`styles.json`). So the cleanup:

- turns a kind that stands on its base (origin `base`) **upright** first:
  onto the flat face it rests on (the largest face of its convex hull that
  faces down, within 40°), else back by the framing's `view_pitch_deg`. A
  **ghost garment** (`ghost` in `kinds.json`: gear) is only turned back by
  `view_pitch_deg`, never stood on its hem (see
  [Ghost garments](#ghost-garments)), and so is a **mannequin bust**
  (`bust`: hair and beards), never stood on the cut across its chest (see
  [Mannequin busts](#mannequin-busts));
- turns a model with **clear walls** (a chest, a shelf, a table, a blade)
  so that the wall that faced the camera most squarely becomes its front:
  the turn within 45° of facing the camera that lines its walls up with
  the axes. Image models don't always turn the subject the way the framing
  asks: on the test set they turned the chair, the bookshelf and the
  workbench the other way, and this still finds their fronts;
- turns a **mannequin bust** (hair and beards) by the mannequin: near the
  view's turn or the turn the other way, whichever a mannequin bust fits
  best, lined up by its mirror plane there (see
  [Mannequin busts](#mannequin-busts));
- turns any other model without clear walls that is **mirror-symmetric**
  (an anvil, a lantern, a pair of gloves) by its mirror plane the same way:
  the vertical plane through its surface's centroid that maps its surface
  onto itself best (mirrored points on its surface are nearest the rest),
  turned within 45° of facing the camera to line up with the axes. So the
  front is the side of the subject that faced the camera most squarely,
  as with walls: a bust's face, but an anvil's long side, not its horn.
  The symmetry is clear when the mirrored points are on average at most
  1.5% of the model's size off, and at most half as far off as for the
  median plane (`MIRROR_FIT`, `MIRROR_CLARITY`): a round potion bottle is
  much the same in every plane, so it has none;
- turns any other model (round, or asymmetric: a bottle, a rock, a
  mushroom cluster) round by 180° + `view_yaw_deg`.

`--yaw-offset DEG` turns every model in the run further. The report's
second line says how a model was turned. Check the front view of the
review render (see [Checking the cleanup](#checking-the-cleanup)). On the
test set every model with clear walls or a mirror plane came out facing
the front, though Z-Image Turbo turned most subjects to the viewer's right
where the framings ask for their left: the beard bust, the anvil (long side
to the camera), the lantern, the gloves and the boots, which the view's
turn left 35° to 70° off the front. A model with neither comes out right
only when the image turned it the way the framing asked; fix such a model
with `--only ID --yaw-offset DEG`. An asymmetric hairstyle (a side braid)
on a bust may have no clear mirror plane either, which is why busts are
turned by the mannequin (#96).

![The test set's beard bust and anvil: the raw model seen from the camera that took the image; the cleaned LOD0 from the front turned by the view's yaw, as before #94, and turned by its mirror plane; and from the framing's three-quarter view](images/cleanup_mirror_front.jpg)

#### Ghost garments

A garment is made as if worn by an invisible man (`gear_ghost_3q`), and
its hem is no base. Stood on the largest flat face of its hull, as every
other kind with its origin at its base is, the test set's vest leaned 23°:
the face through its V-front points and its back hem (4.2% of its hull,
just over the 4% share). Leaning, it had no mirror plane (2.6% of its
size off), so it got the view's turn, which left it facing sideways,
0.505 m deep. Measured on the raw models, before any
turn (the tilt of the axis of the torso, from the faces' normals, and the
flat face the cleanup stood it on):

| Model | The torso's axis, raw | The flat face under it | After #145 |
| --- | --- | --- | --- |
| `vest_ghost_1` | 0.6° off upright | 4.2% of its hull, 23.0° | upright as made; its mirror plane (0.8% off) turns it to the front, 0.30 m deep |
| `coat_ghost_1` | 3.9° | 4.7%, 7.4° | upright as made |
| `tunic_ghost_1` | 3.0° | 5.7%, 2.3° | upright as made |
| `breastplate_ghost_1` | 3.4° | none (2.2%): pitch undone already | unchanged |

Pixal3D builds the invisible body upright, and the gear framing's pitch
is 0°, so the garment needs no support face: since #145 the kind `gear`
has `"ghost": true`, and the cleanup only undoes the framing's
`view_pitch_deg`. A bound on the support face's tilt would not do: the
coat's 7.4° is wrong, while the barrel's 23.9° (8.9° more than the
framing's 15°) is Pixal3D's error, which the support face corrects. The
other 31 test models turn exactly as before. All four garments, and the
goggles (a prop, not gear, stood on the flat face under them as before),
stand upright and face the front.

#### Mannequin busts

Hair and beards are made on a mannequin bust (`hair_on_mannequin_3q`),
and the image cuts the bust off across its chest, where it leaves the
frame: often on a slant. Stood on that cut, as any other kind with its
origin at its base is, 9 of queue_01's 34 busts leaned: the owner tagged
them all `cleanup:leans`, none of them visible in the source image (#163).
Measured on the raw models (the flat face the cleanup stood each on, and
its share of the hull):

| Busts | The flat face under it | Owner's verdict |
| --- | --- | --- |
| 19 of the 25 kept | none (1.0–3.8%): only the pitch (0°) undone, upright as made | `keep` |
| the other 6 kept | 2.1°–8.1° (5.0–16.7%), and `beard_wild_long_2` 19.8° (8.4%) | `keep` |
| the 9 leaning | 13.8°–36.8° (4.0–9.0%): `beard_spade_4` 36.8°, `beard_full_round_2` 31.2°, `hair_side_braid_1` 24.2°, `hair_long_braid_1` 23.9° | `cleanup:leans` |

So Pixal3D builds the bust upright, as it does the ghost garments'
invisible body, and the hair framing's pitch is 0°: the cut is no base,
and a bound on its tilt would not do (the 9 leaning ones' cuts are
13.8° and more, one kept one's 19.8°). Since #163 the kinds `hair` and
`beard` have `"bust": true`, and the cleanup only undoes the framing's
`view_pitch_deg`, as for a ghost garment. Upright, a bust is also more
symmetric: the best vertical mirror plane of 5 of the 9, measured, fits
0.8–2.3% of their size, against 2.2–4.6% stood on the cut (`beard_spade_4`
now has a clear one), and the best plane at any tilt is within 3° of
vertical. The 9 were cleaned again and stand upright (`hair_long_braid_1`
was also the test set's, which leaned backwards); `beard_full_round_2`
(2.2% off) and `hair_long_braid_1` (1.55%) still have no clear mirror
plane, so they get the view's turn, which leaves them facing about 70° off
the front, as they did before (see #96). The 25 kept, approved before,
were left as they were.

The mirror plane alone can't find a bust's front, because the hair on the
bust needn't be symmetric. On queue_01's 34 raw busts, upright (#96):

- 9 have no clear mirror plane (1.5% to 2.3% of their size off, or, for
  `hair_short_curls_1`, 1.1% but hardly better than other planes): a
  braid over one shoulder (`hair_long_braid_1`, `hair_side_braid_1`), a
  side part, a full beard, a cast shadow's plate under the bust. They get
  the view's turn, and the image model turned 5 of them 35° to the
  viewer's right where the framing asks for the left, so they face 70°
  off;
- `hair_low_ponytail_3`'s best plane (0.7% off) is the one across the
  bust, not down its middle: lined up with the front, it faced 90° off.

The bust under the hair is much the same in every image, though. So since
#96 the cleanup turns a bust (`bust` in `kinds.json`) by the mannequin.
It looks for the front only near the view's turn and near the turn the
other way, within 20° of each: queue_01's fronts are at most 13° from the
nearer. There it finds the mirror plane as above, but measured over the
70% of the mirrored points nearest the surface, so a braid's mirror image,
which falls in the air, is left out; when that plane is clear (1.5% off at
most, and not at the window's edge) it is lined up with the front, else
the turn that fits the mannequin best within the window (every 5°) is
taken. Of the two sides, the one that fits the **mannequin bust** best
wins: `tools/blender/mannequin_bust.json`, 2,000 points on the raw
`hair_buzz_cut_3` (a buzz cut is the bust's own shape), turned by its
mirror plane (0.4% off) and made symmetric, without the bottom 30% of its
height, where the images cut the bust off differently and a cast shadow's
plate can be (`tools/blender/make_mannequin_bust.py` makes it). Turned to
each side, it is scaled and moved to fit the model best, matching each of
its points to the nearest on the model and fitting the 95% that are
nearest (a long beard or a braid covers the rest); its fit is how far
those are on average.

On queue_01, every bust has a clear plane on one side (0.4% to 1.2% off),
and the mannequin fits that side best for all 34, the other side 1.2 to
7.8 times as far off. Each faces the front, in a front render of the raw
model turned so. Without the mirror planes, the mannequin alone chooses
the same side for all 34, within 8° of their planes; it is only as exact
as the mannequins in the images are alike.

Eight of the approved queue_01 busts faced off the front, so they were
cleaned again (their verdicts stand; they were approved again after a look
at their renders): `beard_full_round_2`, `hair_long_braid_1` and
`hair_low_ponytail_3` (60° to 85° off), `beard_wild_long_2` (turned
off, and stood on a 20° slant of its cut before #163),
`beard_boxed_short_1`, `hair_short_curls_1`, `hair_side_braid_1` and
`hair_topknot_shaved_sides_2` (8° to 14° off; the view's turn, or a
mirror plane that the hair pulled aside). Turned back by the view's turn
and turned again the new way, the LOD0 of each of the other 26 comes out
within 5° of how it is (`hair_straight_shoulder_3`, whose cast shadow's
plate spoils that, faces the front by eye), so they were left as they
were.

### Squaring up

Pixal3D builds a model from one perspective image, and a boxy model can
come out with walls that lean a little. The owner's review of the test set
(#102) wasn't sure the cleaned chest and crate were still rectangular, so
they were measured first: on the raw model (turned as the cleanup turns
it) and on the cleaned LOD0, orthographic front, side and top renders
(`render_cleanup_review.gd --ortho`), and the angles of their walls. A
wall is the dominant flat region facing each side, found as the cleanup
now finds it (see below); the cleaned LOD0 is measured on the same region
(the raw model's points on the wall, moved to the nearest point of LOD0).
Each cell is a wall's lean from upright (+ when it moves towards +X or +Y
as it rises; +X is the model's right as you face its front, −Y its front)
and its turn from square in plan, and the top's tilt from level, in
degrees:

| Model | | +X | −X | +Y | −Y | Top |
| --- | --- | --- | --- | --- | --- | --- |
| `chest_ironbound_1` | raw | +0.9 / +0.1 | +1.5 / −0.2 | +1.1 / −0.7 | −2.2 / +1.6 | (domed) |
| | cleaned | +0.5 / +0.3 | +1.7 / −0.2 | +0.2 / −0.6 | −1.5 / +1.6 | |
| | squared up | −0.2 / +0.1 | +0.3 / −0.1 | −0.8 / +0.1 | +0.4 / +0.2 | |
| `crate_wooden_1` | raw | −2.3 / +0.2 | −0.1 / −1.7 | −2.7 / +0.9 | +0.4 / −1.1 | (open) |
| | cleaned | −2.2 / +0.3 | −0.2 / −1.5 | −2.6 / +0.8 | 0.0 / −1.4 | |
| | squared up | −0.2 / +0.1 | −0.1 / +0.2 | 0.0 / 0.0 | −0.1 / 0.0 | |
| `table_tavern_1` | raw | (legs) −3.1 | (legs) +0.5 | (legs) −2.2 | (legs) −0.2 | 1.1 |
| | cleaned | −3.0 | +0.5 | −2.0 | −0.3 | 1.0 |
| | squared up | −2.9 | +0.5 | −2.0 | −0.3 | 0.1 |
| `barrel_oak_1` | raw | (staves) −0.3 | +0.1 | −0.4 | +0.1 | 0.5 |
| | cleaned | −0.7 | +0.4 | −0.4 | +0.3 | 0.2 |

So the lean comes from Pixal3D, not the cleanup: the cleaned LOD0 keeps
the raw model's angles to within about 0.8°, as its 0.5% tolerance lets
it. And it is more than the 2° that shows: the crate narrows towards the
top, two of its walls leaning in 2.3° and 2.7° while the other two stand
upright (as a reconstruction from a perspective view might), and its walls
are turned up to 1.7° from square in plan; the chest's front leans out
2.2°. The barrel and the table's legs are
round or splayed on purpose; the table's top tilts 1.1°.

So the cleanup **squares up** a model of the kinds `furniture` and
`container` (`"square_up": true` in `kinds.json`; props in every other
way), after it is turned and scaled and before it is remeshed, so its
tolerance is measured against the squared shape:

- only when it has **clear walls** (see [Orientation](#orientation)): a
  barrel has none, and is left as it is;
- its **walls** are the dominant flat region facing each of +X, −X, +Y and
  −Y: of 200,000 points on its surface, those in the outer half of the
  model on that side (not the inner face of a table's leg, nor the inside
  of the opposite wall) facing within 30° of the axis, the most of them at
  one depth (to 0.8% of its size), with a plane fitted to them. A wall
  counts when it is **solid** (its points cover 70% of the rectangle they
  span: the test set's walls covered 78% or more, the table's legs 38% to
  59%, so their splay stays), spans half the model's height, and leans and
  turns at most 5°;
- its **top** is the dominant flat region facing up in its upper half
  (not an open crate's floor), when it is solid too (not the crate's rim),
  spans half its width and depth and tilts at most 5°;
- **every vertex** is then moved, not just the walls': across, in
  proportion to its height and its place along the other axis, so each
  wall is upright and square with the axes, and a pair of walls parallel;
  and up or down, in proportion to its height, so the top is level. A lock,
  a band or a handle on a wall moves with it. This is done six times, as
  each fix shifts the others a little, each pass straightening the walls
  the one before it found (a wall turned more than 5° at first can come
  within it), every pass measuring on the same 200,000 points' seed so its
  fixes settle. The model is kept as the pass that brought it nearest
  square left it, or as it was when none did; then it is scaled back to
  its `size_m`. Measuring on fresh points each pass, as the cleanup first
  did, chased a wall that isn't quite flat: the test set's bookshelf's back
  bows by a few centimetres, so each pass's plane through it came out
  turned differently, and after two passes the bookshelf was 2.1° off
  where it had been 1.6° (#129); it is now 0.1° off.

The report says what it did, on the line after the turn:

```
  squared up: it leaned 2.5 deg at most (+x -2.3, -x -0.1, +y -2.5, -y +0.5), its walls turned 1.7 deg at most from square in plan; now 0.1 deg at most (+x -0.0, -x -0.0, +y -0.1, -y -0.0)
```

and `--report` gives it as `lean` (before and after, in degrees). When no
pass brought it nearer square, the line says `not squared up: it leaned
...; none of 6 passes brought it nearer square, so it is left as it was`,
and `lean` is the same before and after. Squared up, the chest's LOD0 is
730 triangles (0.47% off), the crate's 1,818 (0.49%) and the table's 768
(0.50%), against 768, 1,992 and 840 as props.
Give a model that is boxy but shouldn't be squared (a deliberately
lopsided cabinet) the kind `prop`.

![The test set's chest and crate, from the front, the side and the top, orthographic, with plumb lines up from the base's corners: the raw model turned as the cleanup turns it, the cleaned LOD0 as a prop, and the cleaned LOD0 squared up as a container](images/cleanup_square_up.jpg)

### Round footprints

The test set's barrel is oval from above, so the round props were
measured too (#112): the barrel, the potion bottle, the lantern and the
mushroom cluster. The raw model, turned and scaled as the cleanup turns
and scales it, and the cleaned LOD0 were each cut into 40 horizontal
slices of their surface. Each slice was split into its separate pieces, each piece's
outline found (the farthest point in each of 120 directions from its
centre), and the ellipse with the same area moments fitted to it.

The table gives, for each round part, the slices it spans (as a share of
the height), the ratio of the ellipse's axes (the median over those slices,
and the range), the turn of its long axis from the model's X axis (its
width), and the angle between its short axis and the line of sight of the
camera that took the image, turned as the model is (0° when the model is
squashed along the depth). A turn means nothing for a part that is round
within about 3%, so it is left out:

| Model | Part | Slices | Raw: long : short | Long axis from X | Short axis from the line of sight | Cleaned: long : short |
| --- | --- | --- | --- | --- | --- | --- |
| `barrel_oak_1` | staves | 0–100% | **1.189** (1.062–1.225) | +0.7° | 0.3° | 1.188 (1.065–1.218) |
| `potion_bottle_1` | body | 6–62% | 1.007 (1.001–1.017) | | 87° | 1.008 |
| | neck | 65–82% | 1.020 (1.015–1.030) | | 83° | 1.018 |
| `lantern_brass_1` | fount | 0–7% | 1.024 (1.020–1.043) | | 75° | 1.025 |
| | globe | 28–55% | 1.015 (1.005–1.191) | | 65° | 1.017 |
| | chimney | 70–80% | 1.014 (1.009–1.064) | | 74° | 1.017 |
| `mushroom_cluster_1` | big cap | 73–100% | 1.041 (1.030–1.056) | +40° | 10° | 1.038 |
| | left cap | (its own plane) | 1.114 | | 19° | |
| | right cap | (its own plane) | 1.175 | | 24° | |

The globe's 1.19 is a slice through the wire guard. The two small mushroom
caps lean out 8° and 10°, so each was measured in its own plane (across the
mean normal of its top), not in horizontal slices. Each is partly hidden in
the image behind the big stem.

So:

- **The barrel is squashed along the depth**, by 19% over the whole
  height of its staves (0.82 m wide, 0.69 m deep), with its short axis
  within 1° of the camera's line of sight. Its top rim is less squashed
  (1.06–1.07 : 1). Pixal3D also stood it up 23.9° from upright where the
  framing asks for 15° (the bottle came out at 14.8°). Whether the two
  errors are linked is not known. The cleanup keeps the footprint to within
  1%.
- **The other round parts are round**, the bottle's body to within 1% and
  the lantern's and the big cap's to within 4%. Only the big cap's short
  axis is near the line of sight; the bottle and the lantern are, if
  anything, a little longer along it. The small caps are oval, but not
  along the depth. They are organic, and partly hidden in the image.

Pixal3D doesn't squash the depth in general, then, but sometimes does, and
by a lot: the barrel by 19%, far over 5%. Making it again
costs a GPU session and may come out oval again, so the fix is in the
cleanup: a kind flag that makes such a model round, as `square_up` does
for boxy kinds (see [Rounding up](#rounding-up), #126). It has to follow
the height, not stretch by one factor, since the barrel's rim is rounder
than its staves. One squashed
model in four says nothing about the depth of boxy props in general: a
box's true depth can't be read from its model, as a round thing's can.

![The test set's round props: the raw model turned as the cleanup turns it, from the front; and from the top, orthographic, raw and cleaned, with a red circle as wide as the round part's widest slice (the barrel's staves, the bottle's body, the lantern's fount, the big mushroom cap) and a blue tick on the side the camera that took the image was on](images/cleanup_round_footprints.jpg)

### Rounding up

So the cleanup **rounds up** a model of the kind `vessel` (`"round_up":
true` in `kinds.json`; a prop in every other way), after it is turned and
scaled and before it is remeshed (#126):

- it cuts 400,000 points on the model's surface into **40 horizontal
  slices**. Each slice's **outline** is the farthest point in each of 120
  directions from its centre, and its **ellipse** the one with the
  outline's area moments (#112's measure, on the whole slice);
- a slice is **round or oval** when its ellipse fits it: no direction is
  empty, and its outline is at most 3% off the ellipse (the root mean
  square of each direction's radius, as a share). The test set's barrel
  slices are 0.4–1.7% off, the potion bottle's body 0.2–2.1%; the
  lantern's other slices, through its frame, 4.7–42%, and the mushroom
  cluster's, through its several stems, 6.9–42%;
- it goes on only when such slices span **half the model's height** (its
  main body; not a lantern, whose frame round the globe isn't round), the
  median of their ratios is **1.02 : 1 or more** (rounder is round enough),
  and the **long axes** of the oval ones are turned the same way, within
  **5°** of their mean;
- each slice's **factor** is the stretch along the common short axis that
  makes its outline's area moments the same along both axes. A slice that
  isn't round or oval gets its neighbours' (the ends the nearest's), and a
  running median of three slices smooths them. **Every vertex** is
  stretched along the short axis by the factor at its height (in
  proportion between the slices' middles), about the slices' common centre;
  then the model is scaled back to its `size_m`. The stretch follows the
  height to within a slice (a fortieth of it): a change of oval sharper
  than that, a step, keeps a few percent of it there.

The report says what it did, on the line after the turn:

```
  rounded up: its round slices (100% of its height) were 1.189 : 1 (median; 1.063 to 1.225), their long axes +0.7 deg from x and 2.3 deg apart at most; stretched 1.069 to 1.224 along the short axis; now 1.002 : 1 (median; at most 1.014)
```

and `--report` gives it as `oval` (the most oval round slice before and
after, long : short). On the test set, as vessels:

| Model | Report | Footprint | LOD0 |
| --- | --- | --- | --- |
| `barrel_oak_1` | rounded up: 1.189 : 1 (median) to 1.002 : 1 (at most 1.014) | 0.82 x 0.82 m (was 0.82 x 0.69) | 1,656 triangles, 0.46% off (1,446 as a prop) |
| `potion_bottle_1` | not rounded up: round already (1.009 : 1) | | 730, as a prop |
| `lantern_brass_1` | not rounded up: only 10% of its height is round or oval in plan | | 1,818, as a prop |

The cleaned barrel's LOD0, measured as #112 measured it (each piece of each
slice), is 1.001–1.016 : 1 over the whole height of its staves, its rim
included. The stretch followed the height: from 1.224 at the staves' widest
oval to 1.069 at the rim. The barrel's footprint is the width the camera
saw, 0.82 m: the stretch lengthens the short axis, the depth Pixal3D
guessed, rather than shortening the long one.

![The test set's barrel, from the front, the right side and the top, orthographic: the raw model turned as the cleanup turns it, the cleaned LOD0 as a prop, and the cleaned LOD0 rounded up as a vessel; on the top views a red circle as wide as the widest slice, and a blue tick on the side the camera that took the image was on](images/cleanup_round_up.jpg)

### Textures

All three are baked from the raw model, with Cycles on the CPU, at the
kind's texture size:

- the **albedo**: the raw model's base colour;
- a **normal map** (tangent space) of the **broad forms** only: baked from
  the shell simplified to 30,000 triangles and shaded smooth, so the
  painterly shader's banded light follows the shapes, not the scan's noise;
- the **condition mask**, for per-instance wear (#89; the prop shader's
  `condition_mask`, see DESIGN.md, "Art direction"), 1 where the feature
  is:
  - **R, cavities**: ambient occlusion of the shell (crevices, the gaps
    between planks);
  - **G, convex edges**: where a coarser (64-voxel) remesh is pointy;
  - **B, metal**: the raw model's metallic.

  The `.glb`'s material doesn't reference it: glTF has no slot for such a
  mask, and its occlusion and metallic-roughness slots would read these
  channels as other things.

All three are **PNG files beside the `.glb`**, `<id>_<n>_albedo.png`,
`<id>_<n>_normal.png` and `<id>_<n>_condition.png`, each stored once
(#147, decided on 2026-12-17). The `.glb`'s material references the albedo
and the normal map by URI rather than embedding them: Blender exports the
model as glTF Separate with the saved PNGs as they are, and the cleanup
packs its JSON and `.bin` into the `.glb`, leaving the images as URIs.
Godot's import then loads them as the project's own imported textures,
like every other texture, and extracts nothing; an embedded image would be
extracted beside the `.glb` (Godot's default, "Extract Textures") as a
second copy the manifest doesn't list. Since the cleanup knows all four
names, it lists them all, with the model's provenance, and triage
approves or drops them together. Outside the project
(`render_cleanup_review.gd`, the tests) the `.glb` loads its textures from
beside it the same way.

The material is matte (roughness 1, metallic 0) and single-sided, for the
[painterly prop shader](../scenes/world/painterly_prop.gdshader); metallic
and roughness only survive in the mask.

Every bake **fills the whole texture**, not just a margin round LOD0's UV
islands: each texel the bake doesn't reach (between the islands, or a spot
where its rays missed the source) takes the value at the nearest edge of
what it did (Blender's "Extend" margin, as wide as the texture). LOD1 and
LOD2 share LOD0's UVs, and some of their faces span the gaps between its
islands: where the collapse merged vertices across a seam, or where a
face carried over onto an island (see [Budgets](#budgets)) covers a dent
in it. With the old 8 px margin those gaps were black, and such faces
showed as **dark slits** in the LODs, the geometry under them whole: a
flat-coloured render of the same LODs had none (#146). In the front and
three-quarter views, black was 1.7% of the ghost coat's LOD2, 0.9% of the
vest's and 0.4% of the tunic's, and as much on solid models (the battle
axe 3.8%, the ornate key 5.2%, the flintlock 1.7%). Every texel the bakes
reached is as it was, and so is every LOD's mesh (compared over the
35), and the cleanup takes no longer (the 35 in 1,022 s, against 1,088).

![The condition mask of the iron-bound chest from the test set, on its LOD0, from the front right and the back left: the cavities (R), the convex edges (G) and the metal (B)](images/cleanup_condition_mask.jpg)

### Foliage

Trees, bushes and other foliage are **out of scope**. Their leaves,
needles and twigs break up into fragments when the model is remeshed, and a
solid low-poly mesh can't stand for them. The foliage test remeshes the
model as it is (not thickened; see [Thin sheets](#thin-sheets)), 256
voxels across. When the fragments are 4% of the area or more, it remeshes
it again, 512 voxels across, and when they are still 1% or more there,
the cleanup reports the model as "needs a foliage approach",
writes nothing for it, and goes on with the next. So does a model whose
shell can't be simplified to its ceiling even at 64 voxels. Such a model
doesn't fail the run: the summary lists it apart from the failures.
Trees and bushes are procedural instead, and the pipeline makes only
their bark and leaf textures (see [Tree textures](#tree-textures) and
[`DESIGN.md`](DESIGN.md#trees-and-foliage); #92, #99). Thin gear breaks
up at 256 voxels too, but holds at 512, so it is cleaned up (see
[Thin gear](#thin-gear)).

### Thin gear

Pixal3D builds **every surface as a thin sheet**: two faces about 0.55
voxels of the 256-voxel shell apart (the median distance from a point on
the surface, inward, to the opposite face: 0.55–0.63 voxels in the ghost
garments and the goggles, 0.5–0.7 in the chest, the anvil, the hat and
the gloves). A closed model's inside is enclosed, and the remesh fills
it. A hollow, open model (a garment worn by the gear framing's
invisible man, open at its neck, hem and sleeves; goggles, whose lens
and eye cups are open shells) is nothing but that sheet. Remeshed as it is, 256 voxels across, the
sheet survives only where the voxels' centres fall inside it, so it
breaks up into lace: bands where it runs at a slant to the voxels' grid
cut islands out of it. Until #141 that made three of the test set's four
ghost garments, and the goggles, "foliage". Measured on the test set (the
fragments' share of the area):

| Model | As it is, 256 voxels | 512 voxels | The shell (thickened) | What breaks off at 256 voxels |
| --- | --- | --- | --- | --- |
| `coat_ghost_1` | 4.1% (519 pieces) | 0.00% | 0.00% | islands of cloth all over the coat; 99% of their area within 2 voxels of the main piece (cut out of the cloth, not hanging off it) |
| `vest_ghost_1` | 4.4% (1,004) | 0.00% | 0.00% | the same, all over the vest (98% within 2 voxels) |
| `breastplate_ghost_1` | 7.2% (1,110) | 0.09% | 0.01% | the same, and most of the two skirt plates and the middle of the chest plate, cut out whole |
| `goggles_brass_1` | 10.7% (1,000) | 0.00% | 0.00% | the lens, the brass rim round it and the sides of the eye cups |
| `tunic_ghost_1` | 0.17% (17) | 0.17% | 0.16% | mostly a scrap floating 20 cm from it, apart in the raw model too (its cloth is a little thicker, 0.63 voxels, and holds) |
| `tree_oak_1` | 5.1% (939) | 3.4% | 0.6% | leaf clumps all over the crown |
| `tree_pine_1` | 6.8% (229) | 3.0% | 0.3% | needle clumps |
| `tree_dead_1` | 8.7% (724) | 2.3% | 1.1% | twig tips and the crown's smallest branches |

At 512 voxels the sheet is over a voxel thick, and the garments' cloth
holds (0.09% at most), while the trees' leaves, needles and twigs still
break off (2.3–3.4%): most are pieces apart from the tree in the raw model
already (3.8–6.4% of the trees' area is apart from their main piece
there). The 1% bound sits between, with room both ways. The thin-sheet
thickening (#111) was never the problem: the shell is thickened, 0.6
voxels each way, which makes the sheet 1.75 voxels thick, and keeps the
four whole (one piece each); only the foliage test, which must not
thicken, broke them up. Counting the raw model's
own pieces would not tell the two apart: the goggles' lens and rims are
separate raw pieces (15% of its area) that touch the frame, and the
remesh joins them. Nor would a fragment bound per kind: the goggles are
a prop, as the trees are.

A model that passes this way says so in the report ("thin sheets, not
foliage: 4.4% of its surface breaks off into fragments when it is
remeshed as it is, but 0.00% at 512 voxels"). The second remesh is only
made for a model that broke up at 256 voxels, and its pieces are counted
in numpy, not in a bmesh: the test set's trees take 9–17 s and at most
3.6 GB in all.

The four clean up (see [The test set](#the-test-set)). The vest was stood
on the plane of its V-fronted hem, so it leaned 23° and faced sideways,
until #145 (see [Ghost garments](#ghost-garments)). The LODs of thin cloth
showed dark slits until #146. The cloth's two faces do cross in its
LODs, as the collapse moves them more than the cloth is thick (in 23% of
the tunic's LOD0 already, and 61% at a quarter of its triangles), but a
crossing doesn't show: the face in front of the other faces away and
isn't drawn. The slits were the black between LOD0's UV islands, which
the bake now fills (see [Textures](#textures)).

### Provenance

Each asset's entries in `tools/asset_manifest.json` (the `.glb` and its
three textures) carry what it takes to make it again:

```json
"res://assets/generated/props_01/chest_ironbound_1.glb": {"tool": "res://tools/blender/cleanup_generated.py", "status": "draft", "batch": "props_01", "id": "chest_ironbound", "image_sha256": "…", "variant": 1}
```

`image_sha256` is the hash of the kept source image,
`<data>/<batch>/<id>_<n>.png` (or `--images DIR`). The images are the one
part of the pipeline that can't be made again, so the run refuses to
record an asset without one. A run with `--out` elsewhere touches no
manifest, unless `--manifest` names one.

### The test set

The first GPU session's 35 test models (`asset_batches/test3d_01.json`,
`test3d_02.json`; the raw models are the owner's), cleaned up on a laptop (4 at a time), each
as the kind it should have: furniture and containers squared up (#102, #129),
vessels rounded up (#126), thin sheets thickened (#111). LOD0 triangles,
LOD1 and LOD2, and LOD0's error:

| Model | Kind | LOD0 / LOD1 / LOD2 | Error | |
| --- | --- | --- | --- | --- |
| `anvil_1` | prop | 878 / 436 / 218 | 0.50% |  |
| `axe_battle_1` | weapon | 208 / 102 / 50 | 0.45% |  |
| `barrel_oak_1` | vessel | 1,656 / 822 / 410 | 0.46% | rounded up |
| `beard_full_1` | beard | 1,140 / 566 / 282 | 0.47% |  |
| `bed_straw_1` | furniture | 2,752 / 1,368 / 684 | 0.49% |  |
| `bookshelf_1` | furniture | 1,446 / 718 / 360 | 0.48% |  |
| `boots_leather_1` | prop | 2,386 / 1,186 / 592 | 0.49% |  |
| `bow_recurve_1` | weapon | 238 / 118 / 58 | 0.46% |  |
| `breastplate_ghost_1` | gear | 2,334 / 1,160 / 580 | 0.50% | thin sheets, not foliage (#141) |
| `chair_wooden_1` | furniture | 606 / 300 / 162 | 0.50% | not squared up (no solid wall) |
| `chest_ironbound_1` | container | 730 / 362 / 180 | 0.47% |  |
| `clockwork_device_1` | prop | 3,980 / 1,980 / 990 | 0.54% | over, at the ceiling |
| `coat_ghost_1` | gear | 1,474 / 732 / 366 | 0.49% | thin sheets, not foliage (#141); LOD2 from the 192-voxel shell |
| `crate_wooden_1` | container | 1,818 / 904 / 450 | 0.49% |  |
| `gloves_leather_1` | prop | 1,818 / 904 / 450 | 0.50% |  |
| `goggles_brass_1` | prop | 1,588 / 790 / 394 | 0.48% | thin sheets, not foliage (#141) |
| `hair_long_braid_1` | hair | 4,228 / 2,102 / 1,050 | 0.50% |  |
| `hat_wide_brim_1` | prop | 768 / 382 / 190 | 0.50% |  |
| `key_ornate_1` | prop | 404 / 200 / 100 | 0.47% |  |
| `lantern_brass_1` | prop | 1,818 / 904 / 450 | 0.50% |  |
| `mushroom_cluster_1` | prop | 2,502 / 1,244 / 622 | 0.48% |  |
| `pistol_flintlock_1` | weapon | 402 / 198 / 98 | 0.48% |  |
| `potion_bottle_1` | vessel | 640 / 318 / 158 | 0.49% | round already; 4 cast shadows dropped, 2 of them fused to its foot (#143, #144) |
| `rock_mossy_1` | prop | 926 / 460 / 230 | 0.47% |  |
| `staff_wizard_1` | weapon | 338 / 168 / 82 | 0.46% |  |
| `street_lamp_1` | prop | 336 / 166 / 82 | 0.48% | 2 pieces: its cast shadow became a made-up bracket (#143) |
| `sword_longsword_1` | weapon | 170 / 84 / 40 | 0.50% |  |
| `table_tavern_1` | furniture | 768 / 382 / 190 | 0.50% | LOD2 from the 192-voxel shell |
| `tome_arcane_1` | prop | 506 / 250 / 124 | 0.50% |  |
| `tree_dead_1` | prop | needs a foliage approach (8.7% fragments; 2.3% at 512 voxels) | |  |
| `tree_oak_1` | prop | needs a foliage approach (5.1% fragments; 3.4% at 512 voxels) | |  |
| `tree_pine_1` | prop | needs a foliage approach (6.8% fragments; 3.0% at 512 voxels) | |  |
| `tunic_ghost_1` | gear | 1,716 / 852 / 426 | 0.49% |  |
| `vest_ghost_1` | gear | 930 / 462 / 230 | 0.49% | thin sheets, not foliage (#141); not stood on its hem (#145) |
| `workbench_tinker_1` | furniture | 1,914 / 952 / 474 | 0.49% |  |
| `bush_berry_1` | prop | no raw model (Pixal3D ran out of memory on it) | | |

Every solid prop and weapon cleans up, most of them well under their
ceiling: the longsword in 170 triangles, the chest in 730. Only the
trees are reported as foliage: the ghost garments and the goggles, whose
cloth, lens and eye cups are thin sheets, clean up since #141 (see
[Thin gear](#thin-gear)). Only
the clockwork device is over its tolerance at the ceiling: its gears have
more thin parts than 4,000 triangles can follow. A batch entry can give
such a model a higher `triangles`. Before thin sheets were thickened
(#111), six more were over, from 1.5% (the bookshelf) to 16.5% (the
hair): their sheets broke up into holes, which cost triangles and
lost parts (the lantern's wire bail). The ghost coat, which looked too
broken in the raw model to be usable (551 pieces), cleans up in one
piece since #141; the triage decides. Hair is #43's. Each model took
15–75 s and at most 4.5 GB (the ghost vest).

The owner triaged them on 2026-12-16, and kept 25 (#139). Those 25 are
committed, `approved`, in `assets/generated/test3d_01/` and `test3d_02/`,
cleaned up again from the committed batches, so the committed assets come
from committed inputs. The batches are the owner's, unchanged: they name
`painterly_v3`, the style block the images were made with (restored in
`styles.json` from that session's copy), and give each model the kind it
was written with, before `furniture`, `container` and `vessel` existed. So
the committed furniture, chest, crate and barrel are cleaned as `prop`,
not squared or rounded up, as the owner saw them in triage. The rest are
not committed:

- the three the owner tagged `cleanup:` (`hair_long_braid_1` leans back;
  `potion_bottle_1` and `street_lamp_1` kept a cast shadow, #143, #144)
  are queued as rerolls, in `painterly_v5`;
- the thin gear that the cleanup skipped as foliage before #141
  (`coat_ghost_1`, `vest_ghost_1`, `breastplate_ghost_1`,
  `goggles_brass_1`) has no verdict yet;
- the trees are foliage, for the procedural tree addon (see
  [Foliage](#foliage)), and are neither committed nor queued; the berry
  bush has no raw model.

![Eight of the test set, each cleaned as its kind: each raw model as Pixal3D made it, seen from the camera that took the image; then the cleaned LOD0 in the painterly prop shader, from the framing's three-quarter view and from the front (tools/render_cleanup_review.gd)](images/cleanup_test_set.jpg)

### Trying it without a GPU run

`sample_dense_glb.py` makes dense stand-ins for raw models, turned and
tilted like a framing's: a hair bust (`--shape bust`), the same bust cut
off across its chest on a plane that slants 25° down to its back, as the
images cut busts off (`--shape cut_bust`; see
[Mannequin busts](#mannequin-busts)), the bust with a braid hanging behind
its left shoulder, clear of its back, which has no clear mirror plane, but
has one near its front, clear by a margin, once the braid's mirror image is
left out (`--shape braid_bust`, #171), a messy iron-bound
chest (`--shape chest`: holes, a fin, a hidden inner box, a floating cube,
a metal lock and bands), a slatted crate (`--shape crate`: gaps between
its slats just wide enough to stay open in the 256-voxel shell, so it has
many tiny tunnels, as the test set's table, crate and barrel had before
#111), a leaning box (`--shape box`: it leans 2° to
its side and 3° to its front, its top tilted 1.5°), an open bin
(`--shape bin`: its floor a board 2 mm thick, thinner than a voxel; see
[Thin sheets](#thin-sheets)), an oval barrel (`--shape barrel`: squashed
along its depth, its staves 1.2 : 1 and its rim 1.07 : 1), a vase whose
cast shadow is two flat plates at its base (`--shape vase`; see
[Cast shadows](#cast-shadows)), a pair of boots, the left one on a
doormat as flat as a shadow (`--shape boots`), a light vase on a dark,
cool grey plinth whose cast shadow is a sheet 1 mm thick of the same grey
fused to the plinth's foot (`--shape skirt`; see [Shadows fused to the
foot](#shadows-fused-to-the-foot)), a ghost vest
(`--shape vest`: a hollow tube of cloth 0.56 voxels thick, open at its
neck, hem and armholes, which breaks up when remeshed as it is, 14% of
its area, and holds at 512 voxels; see [Thin gear](#thin-gear)), a ghost
waistcoat (`--shape waistcoat`: the vest, its hem cut to two points in
front that hang 12 cm lower than its back, so the hem lies on a plane
about 20° off level; see [Ghost garments](#ghost-garments)) and a
leafy shrub (`--shape shrub`: 600 loose leaves). The GUT tests
`tests/test_cleanup_*.gd` clean the chest, the crate, the box (as
a container, which it squares up, and as a prop, which it leaves leaning),
the bin (whose floor must have no holes), the barrel (as a vessel, whose
LOD0 must be round within 2% at every height, and as a prop, which it
leaves oval), the vase (whose plates must go, and whose LOD0 must be the
vase alone, at its size), the boots (which must keep both boots and the
doormat), the vase on its plinth (whose shadow must go and whose plinth
must stay, all round), the vest (as gear, not foliage: its shell one piece, LOD0
whole round it, and no LOD on the black between LOD0's UV islands), the waistcoat (as gear: upright, not on its hem, no
deeper than it is, its points at the front), the cut bust (as hair: upright, not on its cut, no deeper
than it is, only its back lowest) and the shrub (still foliage at 512 voxels) up when
Blender is installed.

```sh
tools/blender/run.sh tools/blender/sample_dense_glb.py --shape chest --out /tmp/raw/models/sample_chest_1.glb
tools/blender/run.sh tools/blender/sample_dense_glb.py --shape shrub --out /tmp/raw/models/sample_shrub_1.glb
tools/blender/run.sh tools/blender/cleanup_generated.py --batch tests/fixtures/asset_batches/cleanup_sample.json --in /tmp/raw/models --out /tmp/clean --all
```

It prints:

```
sample_chest_1: raw 67490 triangles -> /tmp/clean/sample_chest_1.glb
  upright on its base (19% of its hull; tilted 15.0 deg); turned 215.0 deg (the wall that faced the camera most squarely to the front; the view's would be 215)
  size 0.900 x 0.675 x 0.750 m (x, y, z; z up), origin at the base
  shell: 448136 triangles in 1 piece; dropped 344 fragments (0.82% of the area)
  LOD0: 234 triangles (ceiling 4000; from the 256-voxel shell), 0.34% of its size off the shell (within its tolerance of 0.5%)
  LOD0: 234, LOD1: 116, LOD2: 56 triangles
  1024 px textures beside it: albedo sample_chest_1_albedo.png and normal map sample_chest_1_normal.png (referenced by the .glb), condition mask sample_chest_1_condition.png
  (13 s, 1.9 GB at most)
sample_shrub_1: raw 8220 triangles -> /tmp/clean/sample_shrub_1.glb
  no flat base (0.3% of its hull), so the view's pitch (15 deg) is undone; turned 215.0 deg (the view's; no clear walls or mirror plane, 2.2% of its size off)
  size 1.088 x 1.122 x 1.200 m (x, y, z; z up), origin at the base
sample_shrub_1: needs a foliage approach, not cleaned up: 54.7% of its surface breaks off into fragments when it is remeshed, and 58.2% still does at 512 voxels (thin leaves, needles or twigs; at most 4% for a solid model, and 1% at 512 voxels for one of thin sheets) (3 s, 1.0 GB at most)
cleanup_generated.py: 1 of 2 cleaned up; 1 need a foliage approach (sample_shrub_1)
```

The crate's LODs come from a coarser shell, on LOD0's texture:

```
tools/blender/run.sh tools/blender/sample_dense_glb.py --shape crate --out /tmp/raw/models/sample_crate_1.glb
tools/blender/run.sh tools/blender/cleanup_generated.py --batch tests/fixtures/asset_batches/cleanup_sample.json --in /tmp/raw/models --out /tmp/clean --only sample_crate_1
…
  LOD0: 878 triangles (ceiling 4000; from the 256-voxel shell), 0.46% of its size off the shell (within its tolerance of 0.5%)
  LOD0: 878, LOD1: 436 (from the 192-voxel shell), LOD2: 218 (from the 192-voxel shell) triangles
```

## Checking the cleanup

Look at every cleaned model before approving it. The owner does, in the
triage app (see [Triaging the models](#triaging-the-models)), which shows
each one as this section's renders do, turning, with its numbers. The
renders below are for a closer look, and for the issues that measure the
cleanup.
`tools/render_cleanup_review.gd` renders each `.glb`'s LOD0 in the painterly
prop shader (or the LODs `--lod N` names, one row each: `--lod 0 --lod 1
--lod 2` to check that the LODs keep the shape and the texture), with its albedo, normal map and condition mask, under the
game's environment:
from the front (it must face you, upright) and from the framing's
three-quarter view. `--ortho` renders three straight, orthographic views
instead, the front, the right side and the top, to see whether a boxy
model's walls are upright and square (see [Squaring up](#squaring-up)), or
a round one is round from above (see [Round footprints](#round-footprints)).
It needs a renderer, so run it under `xvfb-run` on a machine without a
display:

```sh
xvfb-run -a godot --path . -s tools/render_cleanup_review.gd -- assets/generated/props_01 --out /tmp/props_01_review [--only chest_ironbound_1]
```

It writes `<out>/<id>_<n>_review.png` (by default into `review/` beside the
models; don't commit those). Add `--wear 0 --wear 0.5 --wear 1` to render
the model at each wear, one row per wear, to check the condition mask in
use: grime in the cavities, scuffed edges, rust only on the metal. Add
`--normal-strength 0 --normal-strength 0.5 --normal-strength 1` to render
it without its normal map and at each strength of it, one row each, to see
what the baked normal map adds (0.5 is the shader's default; DESIGN.md's
prop look test). Look for: the front, upright; holes or melted
details where the raw model had them right (compare with the source
image); a texture that is smeared or has seams. The cleanup's report says
the triangles, error and LODs. Open the condition mask too, to see that
the metal and the edges are where they should be.

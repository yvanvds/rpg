# Asset lifecycle

An asset's life from draft to approved, and the rules for rebuilding one.

Decided on 2026-12-13 (#72): **an asset we're satisfied with is approved,
and an approved asset is never recreated.** Only an asset we're not
satisfied with is rebuilt. The world is meant to be big enough to explore
for days or weeks, which means thousands of models; a script that rebuilds
everything it owns gets slower with every model, and every change to it
risks moving assets nobody meant to change. Freezing approved assets makes
the committed file the source of truth; the script stays as the record of
how the asset was made.

- **Who approves: Claude.** When the worker that builds an asset is
  satisfied with it, after checking its renders by eye, the asset is
  approved in the same commit. The owner does not approve assets by hand.
  The owner reports problems seen in game; each report becomes an issue that
  puts the named asset back to `draft` and rebuilds it. This still holds for
  script-built assets (props, gear, icons, portraits).
- **Who approves an AI pipeline asset: the owner**, changed on 2026-12-15
  (#132). The owner's `keep` in the triage app approves it (see
  [Queue and triage](art-direction.md#queue-and-triage)). Triage puts every cleaned model
  in front of the owner anyway, and each tag already decides what happens
  to the model next; `keep` is the one that ends its review.
- **Who approves the ground's textures: the owner** (#267), as they are the
  look of the whole continent. The first eight were not approved, and are gone (#305); see
  [The ground's textures](world-building.md#the-grounds-textures).
- **What stands round a house is approved from the start** (the owner,
  2027-01-02, #581): the things, edges, decks and beds of the plots, which
  are in no manifest. Nobody asks for approval of each, and it stays as it is
  until the owner comments on it, in the chat or with F2. Who changes
  `tools/plots/` or a shared piece in `tools/houses/` runs
  `tools/plots/compare_plots.py`; what that lists and the issue didn't ask for
  is put back, or named in the PR with the reason. See
  [Each thing keeps its look](plots.md#each-thing-keeps-its-look).
- **What is frozen**: an approved asset's authored content, its shape and
  its paint. Derived steps may still rerun from the approved asset when what
  they depend on changes: fitting a gear piece to the base body (its shape
  keys and skin), item icons and NPC portraits. Rebuilding the base body
  itself is a change to an approved asset (a new issue, with a reason), and
  refitting every approved gear piece from its stored mesh is the expected
  consequence.
- **The manifest**, [`tools/asset_manifest.json`](../../tools/asset_manifest.json),
  lists every generated file (path, as `res://`) with the tool that made it
  and its status, `draft` or `approved`; an entry may carry a `note`. An
  AI pipeline asset's entries also carry its **provenance** (#88), so it can
  be made again: its `batch`, the asset's `id` in it, the kept `variant`
  and the `image_sha256` of the source image (the kept images are the one
  part of the pipeline that can't be made again). Its
  `hand_made` list names the hand-written files that share the generated
  directories (licence files, the `ShaderMaterial`s). Hand-made and
  third-party assets elsewhere (MPFB, KayKit, Kenney, Quaternius, fonts) are
  out of its scope, and so are the UI theme files `tools/build_ui_theme.gd`
  writes from the tokens (see [UI](ui.md)). The
  [library check](#the-library-check) fails when the manifest and the files
  disagree.
- **At the start** every generated asset was marked `approved`, except the
  amulet (`assets/mossbrook_items/amulet.glb`, its icon and its mask), which
  had a known defect (#71) and was `draft`: its gem and setting had
  overlapping bottom caps. The gem now starts just above the setting's
  bottom; the model was rebuilt on its own (the icon and mask came out
  unchanged, the fault being on the underside) and all three were approved.
- **The tools enforce it** (#73). Every asset tool (`tools/generate_props.gd`,
  `tools/render_item_icons.gd`, `tools/render_npc_portraits.gd`,
  `tools/blender/build_placeholder_gear.py`, `tools/blender/fit_gear.py`,
  `tools/blender/build_hair.py`, `tools/blender/build_base_body.py`) owns
  assets, each named by an id
  (a model's, icon's, gear piece's or hairstyle's file name, an NPC's id,
  `base_body`)
  and made of the files it writes. The rules are in
  [`tools/asset_manifest.gd`](../../tools/asset_manifest.gd), which the unit
  tests cover, and its Python twin `tools/blender/asset_manifest.py`:
  - `--only ID` (repeatable) builds the assets named and writes nothing
    else; `--all` builds every asset the tool owns. With neither, a run
    builds only the assets with a file that is missing, not in the
    manifest, or `draft`, and says which; when nothing is, it writes
    nothing.
  - A run that would overwrite an `approved` file without `--force` writes
    nothing, names the asset and exits non-zero. `--force` is for an issue
    that rebuilds an asset, and for rerunning a derived step on approved
    assets (refitting the gear, re-rendering icons or portraits) when what
    they depend on changed.
  - A run lists each file it wrote that the manifest doesn't know as
    `draft`. **Approving is a manual edit** of the manifest (`draft` to
    `approved`), made after checking the renders by eye; no tool changes
    a status, not even `--force`.
  - The Blender scripts' `--out DIR` outside the repo (a scratch build)
    doesn't read the manifest: it builds every asset named, or all of them.
  - Each tool's commands are in its header; for example, the amulet's
    model and icon:

    ```sh
    godot --headless -s tools/generate_props.gd -- --only amulet
    xvfb-run -a godot --path . -s tools/render_item_icons.gd -- --only amulet
    godot --headless --import
    ```

- **Derived files have their own entries.** A gear piece's modelled mesh
  (`src/<id>.glb`, `src/<id>.json`) and textures are made by
  `build_placeholder_gear.py` (or `fit_gear.py --mesh`); its fitted
  `<id>.glb` and `<id>.json` by `fit_gear.py`. Icons and portraits are
  their tools' own entries. So the tools can rerun a derived
  step on its own, guarded by its own status.
- **Migrating the gear** (#73): the approved pieces' modelled meshes were
  made once by `build_placeholder_gear.py --all --force`, which wrote their
  textures and sidecars byte for byte as before. Their fitted meshes, now
  fitted from the stored `src/` mesh, differ only in normals rounded by the
  round trip through a `.glb` (by at most 0.01; shapes, weights and
  positions are the same), and the gear icons and the portraits of the
  NPCs who wear gear were re-rendered from them (a few pixels at edges).
- **Byte-identical rebuilds** (#59, #66) are now only a convenience while
  iterating on one asset, so that rebuilding it shows only the change you
  made. They are not a requirement: an approved asset is not rebuilt, so
  nothing depends on a rerun reproducing it.
- **Approved assets are simply assets** (decided on 2026-12-21, #237, and
  2026-12-23, #269): an approved asset is just a file. No test rebuilds it
  or measures it again; what is tested, and when, is in
  [Tests and checks](#tests-and-checks). The tools protect an approved file:
  they refuse to overwrite it without `--force`.

**Budgets of the AI pipeline's assets** (#88). A cleaned-up model gets as
few triangles as keep it within an **error tolerance** of the raw scan, not
a fixed number:

- LOD0 is the simplest version of the remeshed scan that stays within the
  kind's `tolerance` of it (0.5% of the model's size for every kind, in
  `tools/asset_pipeline/kinds.json`; the 99th percentile of the distance,
  both ways). The kind's `triangles` is only a **ceiling** (props 4,000,
  weapons 3,000, gear 8,000, hair 12,000), which a batch entry can change
  (`triangles`); a model that needs more stays at its ceiling and the
  cleanup says how far off it is. So simple things come out small: on the
  first test set the longsword is 156 triangles and the iron-bound chest
  840, where the old fixed budget gave every prop 4,000.
- LOD1 and LOD2 are a half and a quarter of LOD0, sharing its texture,
  but never past a looser tolerance (4× and 8× LOD0's), so they never break
  up. When a model's tiny tunnels (gaps between planks) stop LOD0's
  simplification short of that, the LOD is made from a coarser remesh
  whose tunnels have closed, with LOD0's UVs carried over onto it: every
  LOD still shares LOD0's one texture and condition mask (#93).
- The textures are an albedo and a **normal map of broad forms only**,
  baked from the scan simplified to 30,000 triangles, as the albedo has its fine
  shading painted in already; and a **condition
  mask** beside the `.glb`, for per-instance wear (#89): R the cavities, G
  the convex edges, B the metal. Each bake fills the whole texture, so
  the LODs' faces that span the gaps between LOD0's UV islands never show
  them as dark slits (#146).
- **Each texture is stored once, as a PNG beside the `.glb`** (#147,
  decided on 2026-12-17). A cleaned model is four files:
  `<id>_<n>.glb`, `<id>_<n>_albedo.png`, `<id>_<n>_normal.png` and
  `<id>_<n>_condition.png`. The `.glb`'s material references the albedo
  and the normal map by URI instead of embedding them, so Godot imports
  them as ordinary textures (as it does every other texture, its defaults
  with `detect_3d`) and extracts nothing on import. The cleanup knows all
  four names up front and lists them in the manifest as drafts with the
  model's provenance, so triage approves or drops them together, with no
  hand edit. The alternatives were to keep Godot's extraction and list the
  extracted copies (every texture stored twice, about 1.6 MB a model) or
  to import the embedded images as they are (uncompressed or Basis
  Universal, and not hand-editable). The 25 test-set models committed
  before (#139) were cleaned again in this layout; their extracted
  duplicates stay only in git history.
- **A prop that is kept is then built in more detail** (#317, #318), by
  `tools/blender/build_detailed_props.py`, and these budgets no longer hold
  for it. It has 5,000 to 24,000 triangles, set per prop, and Godot makes its
  levels of detail at import, so there are no `_LOD` meshes. In the triage app,
  L steps through those levels, from the full mesh to the coarsest, and the
  line under the view gives each one's triangles (#352). Its four textures
  are WebP, 2048 pixels a side (18 MB of graphics memory), or 1024 (4.5 MB)
  for what is small or thin. All 25 in view at once took 0.1 ms a frame more
  than the cleaned-up ones on the owner's laptop, and 291 MB of textures
  instead of 253. See [Art direction](art-direction.md).
- **Trees and foliage are out of scope.** Leaves, needles and twigs break
  up into fragments when the scan is remeshed, and a solid low-poly mesh
  can't stand for them; the cleanup reports such a model as needing a
  foliage approach and goes on. Trees and bushes are procedural instead,
  and the pipeline makes only their textures (see
  [Trees and foliage](trees-and-foliage.md)). **Thin gear is not foliage**
  (#141): a hollow garment's cloth, a strap or a lens is a sheet thinner
  than a voxel of the shell, which breaks up as leaves do at the shell's
  resolution but holds at twice it, where leaves still break off; such a
  model is cleaned up.

- **Furniture and containers are squared up** (#102). Pixal3D builds a
  model from one perspective image, and a boxy one can come out with walls
  that lean a degree or three (the test set's crate narrowed towards the
  top, two of its walls 2.3° and 2.7° in), which reads as badly made in a
  world of straight buildings. The cleanup itself keeps the lean, within
  its tolerance. So the kinds `furniture` and `container` (props in every
  other way; `square_up` in `kinds.json`) have their solid walls made
  upright and parallel and their top level, by moving every vertex in
  proportion to its height, before the model is remeshed. Splayed legs,
  round and organic things are left alone: a barrel has no clear walls, a
  table's legs aren't solid walls, and a rock or a creature is never of
  those kinds.

- **Vessels are rounded up** (#126). Pixal3D sometimes squashes a round
  model along the line of sight of the camera that took the image: the
  test set's barrel came out 1.19 : 1 from above (0.82 m wide, 0.69 m
  deep), while its bottle, lantern and mushrooms are round to within a few
  percent (#112). An oval barrel next to round ones reads as wrong, and
  making it again costs a GPU session and may come out oval again. So the
  kind `vessel` (barrels, bottles, jars, pots, buckets, columns; a prop in
  every other way; `round_up` in `kinds.json`) has its horizontal slices
  fitted with ellipses and, when the slices that fit span its main body
  and are oval the same way, each stretched along the short axis until it
  is round, before the model is remeshed. The stretch follows the height
  (the barrel's rim was rounder than its staves), and lengthens the depth
  Pixal3D guessed rather than shortening the width the camera saw. A
  vessel whose main body isn't round in plan (a lantern's frame) is left
  alone; something oval on purpose (an oval tub) is a `prop`.

- **Ghost garments stand as worn** (#145). A model whose origin is at its
  base is stood on the flat face under it (a chest's bottom, a vase's foot),
  which also corrects Pixal3D's tilt (the test set's barrel came out 24°
  off where the framing asks 15°). A garment is made as if worn by an
  invisible man, and its hem is no base: where it isn't level (a vest's
  V-front points hang lower than its back) it tilted the vest 23°. So the
  kind `gear` (`ghost` in `kinds.json`) is never stood on its hem: only
  the framing's pitch (0°) is undone, and the invisible body, which Pixal3D
  builds upright, holds it upright.
- **No mannequin busts any more** (#227). From #96 and #163 until #227 the
  cleanup treated the kinds `hair` and `beard` (`"bust"` in `kinds.json`)
  as busts: never stood on the slanted cut across the chest, where the
  image ends the bust (a quarter of the first queue's busts leaned 14° to
  37° on it), and turned to the front by a mannequin bust (points taken
  from a raw bust with a short, symmetric style), since the hair on one
  needn't be symmetric. The game's hair is procedural since #179, and once the owner
  let the busts of `queue_01` go, nothing was left for that support to
  rebuild, so it went with them. The kinds `hair` and `beard` and their
  framing `hair_on_mannequin_3q` stay, only because the batches, the
  queue's taken requests and the recorded sessions that used them must
  stay valid (`test3d_01` among them, with six other kept assets and the
  kept `beard_full_1`). Since #232 (owner's decision, 2026-12-21) they are
  **retired** (`"retired": true` in `kinds.json` and `styles.json`): a
  batch that is only read may name them, but `generate_images.py` refuses
  a batch that does, and `asset_queue.py` a new or waiting request, so no
  new bust is made. The two beard-bust reprompts still waiting
  (`beard_mutton_chops`, `beard_chin_strap`, from #153) were withdrawn;
  a beard style wanted again is made procedurally. See
  [`ASSET_PIPELINE.md`](../ASSET_PIPELINE.md#retired-kinds-and-framings).

The steps, numbers and the test set's results are in
[`ASSET_PIPELINE.md`](../ASSET_PIPELINE.md#the-cleanup).

**Variation at scale** comes from a few scripts that make many assets, not
from one script per model:

- **Parametric families**: one script with many seeds (or parameter sets),
  each result approved on its own and listed in the manifest as its own
  asset.
- **Modular kits**: parts that snap together (walls, roofs, pipes, fences)
  into many buildings and props.
- **Tints**: one model in many colours, as the items' tint and the gear
  pieces' three channels already do.

## Tests and checks

Decided by the owner on 2026-12-23 (#269). The library will hold thousands of
assets, and an approved one has no effect on whether the next change works. So:

| What | When it runs | How long |
|---|---|---|
| [The library check](#the-library-check) | with the game tests, on every change | well under a second |
| [The tests of a tool](#the-tests-of-a-tool) | when that tool changes | seconds; minutes for the Blender cleanup |
| [The check by hand](#the-check-by-hand) | when you run it, on the assets you name | seconds an asset |
| The game tests | on every change | see [`CLAUDE.md`](../../CLAUDE.md#gates) |

**A new asset brings no test of its own.** Build it, look at its renders, run
the check by hand on it, and list it in the manifest. Adding, rebuilding or
approving an asset runs no tool tests, only the library check.

A test of what the **game** does with an asset (loading a style, wearing it,
hiding it under headgear, the `replaces` ids, a sidecar's contract, an NPC's
sheet) is a game test, in `tests/`. It stays cheap: one or two assets, not every
one on every preset.

### The library check

[`tests/test_asset_manifest.gd`](../../tests/test_asset_manifest.gd) is the only
test that goes over every asset. It reads the manifest and the lists of files,
and opens no asset:

- Every file in a generated-asset directory is listed, and every listed file
  exists, in one of those directories. `.import` files and the cleanup's
  reports are ignored.
- Every generated file has a tool, which exists, and a status.
- A cleaned model is listed with its four files, with the same provenance.
- The manifest is written as the tools write it.

It takes about 30 ms for 5,000 assets. A new directory of generated assets goes
in its `GENERATED_DIRS`.

### The check by hand

[`tools/check_asset.gd`](../../tools/check_asset.gd) measures the assets you
name. It is neither a gate nor part of CI. Run it:

- on a **new or rebuilt asset**, before it is approved;
- on **everything worn on the base body**, after a change to that body, or after
  refitting the gear.

```sh
godot --headless --import                                              # after building it
godot --headless -s tools/check_asset.gd -- --only hair_topknot --only boiler
godot --headless -s tools/check_asset.gd -- --worn                     # gear, hair and beards: about 2 minutes
```

It prints what it measured and each problem, and exits 1 when there is one. The
limits are the ones the approved assets were held to when they were made, in
[`tools/asset_checks.gd`](../../tools/asset_checks.gd):

- **Every model**: its triangle budget, its size, standing on the ground.
- **A farm thing** (`assets/farm/`): the same as a prop, but its feet may reach into the ground a little, and faces
  under 1 cm² at a board's worn end may turn from the light (#333).
- **A gear piece or a hairstyle**: its sidecar, its skin and shapes, and clipping
  with the body, and of the hair and the underwear with each chest piece, on the three race
  presets. Clipping on extreme bodies is only noted.
- **A tree**: its materials, linked and all there, and its trunk collider, by what
  its species says, also what it takes from the one it is `"like"`.
- **An AI pipeline model**: what its batch entry asks for, its textures, and the
  owner's `keep`.
- **An icon, a portrait or a tree texture**: its size, its tint mask, how it is
  imported.
- **A ground texture** (by its `_albedo` tile): that its two tiles belong together,
  and that it has no seam.

It looks at no picture, so it does not replace looking at the renders. A new
kind of asset gets a function there, tried on a good and a broken sample in
[`tests/assets/test_check_asset.gd`](../../tests/assets/test_check_asset.gd).

### The tests of a tool

The tests of the tools that make, rent, sort or show assets are in
`tests/assets/`. Each belongs to a tool in `TOOLS` in
[`tools/run_tests.py`](../../tools/run_tests.py), which lists the paths the tool is
made of: its code, the helpers it uses and its tests' samples.

- **They run when the change touches one of those paths**, locally
  (`tools/run_tests.py`) and in CI, which asks the same script. A helper that
  several tools use is in the paths of each, so changing it runs the tests of
  all of them.
- **They use small samples of their own** (`tests/fixtures/`, or made in the
  test), or at most a few assets as examples; never the set of approved assets,
  nor the data those are made from. So
  `data/trees/`, `tools/blender/hair/`, `asset_batches/`, `data/world/`, the
  manifest and the verdicts are not in a tool's paths.
- **A new tool** that will be used again gets an entry in `TOOLS` with its paths
  and its tests. A tool that is done once its asset is approved, and a trial, go
  in `WITHOUT_TESTS`.
  [`tests/test_run_tests_py.gd`](../../tests/test_run_tests_py.gd) fails when a
  tool is in neither, or uses a helper that is not in its paths.
- **An experiment** loses its tests once its decision is made. Its scripts stay,
  as a record.
- After an upgrade of Blender or Godot, run them all:
  `tools/run_tests.py --tools all`.

### Terrain and other built worlds

The same rule holds for the ground of the world (#245, #265 to #268). **The built
world is output**: the gates and CI neither build it nor measure it.

- A terrain tool's tests build a small, made-up area of their own, in seconds
  (such as `tests/fixtures/worldgen/`), and run when the tool changes.
- The real continent is checked by the build itself, or by a command run by hand
  after a build: [`tools/worldgen/check_world.py`](../../tools/worldgen/check_world.py)
  for the coarse map, and
  [`tools/worldgen/check_ground.py`](../../tools/worldgen/check_ground.py) for the
  detailed ground, and
  [`tools/worldgen/check_regions.gd`](../../tools/worldgen/check_regions.gd) for its
  painted regions. [`tools/worldgen/build_water.py`](../../tools/worldgen/build_water.py)
  checks its own water, and `build_trees.py` places no tree where none may be. A new step adds its checks there, or a script beside it.
- A change to the layout (`data/world/layout.json`) runs no tests. Build it, run
  the check, and look at the previews.
- What the game does with the terrain (loading it, walking on it) is a game test,
  on one or two tiles.

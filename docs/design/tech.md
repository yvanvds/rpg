# Tech choices

The engine, the tools and their versions.

- **Godot 4.x**, standard (non-.NET) build. The project is on **Godot 4.8**
  (4.8-stable), installed from the official Linux binary, not the Flatpak,
  whose sandbox would block the game from spawning the host's `claude` CLI.
  CI pins the same version in `.github/workflows/ci.yml` (`GODOT_VERSION`).
- **GDScript**. Not C#, which would need the .NET build of Godot.
- **Renderer**: Forward+ (decided 2026-12-20: Godot 4 has no deferred
  renderer, and the player has no choice of renderer), with V-Sync on and the
  frame rate capped at 60 by default (see [Settings](settings.md)). The
  game should be playable on a modest gaming laptop: for now, 1920 × 1080 on the
  preset Medium with a GPU of the RTX 4050 class. That is a floor, not a ceiling
  on the higher presets (#280; see
  [Ambition and hardware](art-direction.md#ambition-and-hardware)). 3D is drawn with 4× MSAA by default
  (#203), because the procedural hair's strands are cut out by alpha to
  coverage; the player can change it ([Anti-aliasing](settings.md#anti-aliasing)).
- **Jolt Physics** (#371; `physics/3d/physics_engine`), which Godot brings along. With Godot Physics the player's cylinder sank some
  centimetres into the sides of a narrow gully, or between two stones, and could not move any more, nor jump, mostly far from the middle of
  the world. With Jolt that didn't happen in any of our tests, and on the
  continent a physics step's scripts take 0.15 ms instead of 0.35. Jolt reserves some 45 MB of memory for itself, of which it used next to nothing there. For Jolt the rim of a cylinder is a bit round, so the player goes 6 cm onto a step at
  once (`Player.STEP_ONTO`). Before a step at the end of a slope they touch the slope too, and which of the two Jolt names first differs from one millimetre
  to the next, so the player looks for a step among all that they touch (#553).
- **Going up a step** (#554; `Player._step_up()`): the engine takes a step for a wall, so the player is lifted onto it, at most 35 cm, first straight on.
  When that fails they try the same along each wall that they go into beside it, and far enough to stand on it when they come from aside. But only onto a step that they want
  to go at within 60 degrees of straight: more aslant one goes along it. The walls of our houses lean and have beams, and right along them there is no
  room to go up, so they are lifted 1 to 10 cm away from the wall, the least that will do. Along the wall there has to be a step: beside a slope there is none, and one would go up
  it twice as fast. And its top has to be level, to 20 degrees: else one climbs up between two boulders, from one slant to the next. So one goes up every stair of Honeywell and Reedby, looking up to 45 degrees aside, without a stop.
- **Frames between the physics steps** (#354): the physics goes on 60 times a second, and
  a frame shows whatever moves with it between its last two steps, by Godot's physics
  interpolation (`physics/common/physics_interpolation`). Without it the world judders at
  any frame rate that isn't a whole part of 60: at 45 fps every third frame moved on by two
  steps and the others by one, and at 144 more than half of them by none.
  - **What it costs**: who moves is shown up to one step (17 ms) late, at 60 fps too. The mouse
    turns the camera without delay. A faster physics rate would have cost more CPU time
    and still judder at other rates, and one that follows the frame rate would make the
    game itself depend on it.
  - **Who moves something does it in `_physics_process()`.** What goes on in each frame
    instead (a camera, a pickup that turns, the sun) gets
    `physics_interpolation_mode` Off, or it lags and trembles. The swell of the sea goes on by
    the physics too, as those who swim in it do.
  - **Who puts something elsewhere at once** calls `reset_physics_interpolation()` on it
    when it stands there, or it slides there for one step. `Player.leave_water()`,
    `face()` and `load_state()` do that by themselves. A test does it too: a frame in that
    step shows the player in the floor between two rooms, which holds their camera for a
    while, and whether there is such a frame differs from run to run (#559).
  - **What follows somebody on the screen** goes by where they are drawn:
    `Player.get_drawn_place()`, or `get_global_transform_interpolated()`. The rules of the game
    go by `global_position`.
  - **The tools that take pictures** turn it off, as they put things in place in the middle
    of a frame. `tests/drawn_frames.gd` measures how evenly something is drawn.
- **Blender**, run headless from scripts, is a build-time tool for making
  and cleaning up assets, with MPFB for the base body. The game never needs
  it at run time, and CI never runs it: it is not a gate.
  - **Versions**: Blender **4.2 LTS or newer** (the dev machine has 5.3.1)
    with the **MPFB 2.0.18** extension (build 20261010), installed from
    extensions.blender.org into the user's Blender:
    `blender --online-mode --command extension install --sync --enable mpfb`.
    Blender keeps extensions per minor version (`~/.config/blender/5.3/`), so
    after an upgrade (5.2 to 5.3, #261) run that command again, and bring the
    asset packs along by copying
    `extensions/.user/blender_org/mpfb/data/` from the old version's
    directory to the new one's.
  - **Convention**: scripts live in `tools/blender/*.py` and run through
    [`tools/blender/run.sh`](../../tools/blender/run.sh)
    (`tools/blender/run.sh <script.py> [args…]`), which finds `blender`
    (or `$BLENDER`), checks the minimum version and runs the script with
    `--background --python`. It loads the user's
    preferences, not `--factory-startup`, so MPFB is enabled. Scripts take
    their settings from code or data files, never from a hand-edited
    `.blend`. Generated assets are committed, as with
    `tools/generate_props.gd`, and listed in the
    [asset manifest](assets.md); an approved one is not rebuilt.
  - **Smoke test**: `tools/blender/run.sh tools/blender/smoke_mpfb.py`
    builds a default MPFB human with the game-engine rig, exports a `.glb`
    to a temporary directory and prints its counts (14,517 vertices,
    53 bones, 8 blend shapes, which are MPFB's macro targets). The `.glb`
    imports into Godot with a `Skeleton3D` and a skinned mesh.
  - **Base body**: `tools/blender/run.sh tools/blender/build_base_body.py`
    rebuilds `assets/characters/base_body/` (see
    [Player character](player-character.md)), with the slider blend shapes
    and their joint manifest (`blend_shapes.json`). It takes about 25 s; the
    `.glb` is about 12 MB, as 95 blend shapes with normals (the local face
    shapes are stored sparse). A rerun writes the same bytes: the script
    writes its PNGs and manifest itself, and its occlusion rays follow a
    fixed pattern. Like the gear's (#59), that is only a convenience while
    iterating, not a requirement: the base body is approved, and rebuilding
    it takes an issue with a reason (see
    [Asset lifecycle](assets.md)). It fails when a face shape moves
    the cranium;
    `--check-face-target NAME` adds an MPFB target as an extra face shape,
    to see that check fail (with `--out` a scratch directory). The body is
    one asset, `base_body`: without `--only base_body --force` the script
    leaves the approved body alone.
  - **MPFB assets and licences**: the base mesh, its targets (the slider
    shapes) and the built-in rigs with their weights, the game-engine rig
    included, ship inside the extension and are **CC0** (MakeHuman released
    them as CC0 in 2020). So a rigged base body needs **no asset pack**. The
    eyes, eyebrows, eyelashes, teeth, tongue and skins a presentable body
    needs come from the **MakeHuman system assets** pack
    (`makehuman_system_assets_cc0.zip`), whose 94 assets are all **CC0**; it
    is installed on the dev machine (MPFB's "Load pack", into the
    extension's user data). The optional packs are mixed: Skins 01–03,
    Eyebrows 01, Eyelashes 01 and Underwear 01 and 04 are CC0, but others
    are **CC-BY** (among them Bodyparts 02, 03 and 06, and Underwear 02 and
    03), and using an asset from one needs a [`CREDITS.md`](../../CREDITS.md)
    row. The asset packs page
    (<https://static.makehumancommunity.org/assets/assetpacks.html>) lists
    each pack's licence. MPFB's own code is GPL-3.0-or-later; it is a tool and is not
    shipped with the game.
  - **Gear**: `tools/blender/run.sh tools/blender/build_placeholder_gear.py
    --only ID` models, prepares and fits a placeholder piece in
    `assets/gear/` (the others are approved, and the script refuses to
    overwrite them without `--force`). `tools/blender/run.sh
    tools/blender/fit_gear.py --all --force` refits every piece from
    `assets/gear/src/` without modelling it again (after a base-body
    change), and `fit_gear.py --mesh FILE --spec FILE.json` prepares and
    fits a piece modelled elsewhere. See [Gear](gear.md) and
    [Asset lifecycle](assets.md).
- **World map tool** (#245): `tools/worldgen/build_world.py`, in Python with
  **numpy**, and **Pillow** for its pictures (the dev machine has numpy 2.4
  and Pillow 12.3, from the distribution's packages). A build-time tool; see
  [World building](world-building.md#the-coarse-map).
  - **Its terrain-detail experiment** (#246, `tools/worldgen/experiments/`)
    needs Landlab, Numba and PyTorch, in a virtual environment **outside the
    repo**, with its own Python 3.14. No other tool and no gate needs it; see
    [Repeating the comparison](world-building.md#repeating-the-comparison).
  - **The detailed ground** (#265, `tools/worldgen/build_ground.py`): erosion
    with **Landlab** 2.12 (MIT) and **Numba** (BSD), in a smaller virtual
    environment outside the repo, from `tools/worldgen/requirements.txt`; see
    [The detailed ground](world-building.md#the-detailed-ground).
  - **The Terrain3D trial** (#247, `tools/trials/terrain3d/`) is a Godot project
    of its own that downloads the addon Terrain3D 1.1.0; see
    [Repeating the trial](world-building.md#repeating-the-trial). The addon was
    chosen for the ground on 2026-12-23, and is in the game's project too (see
    "Ground" below).
- **AI asset pipeline** (#42): Python scripts in `tools/asset_pipeline/`
  that run on a rented GPU (vast.ai): Z-Image Turbo for text to image,
  Pixal3D for image to 3D, set up by `setup_instance.sh`, on an instance
  `vast_session.py` rents, checks and destroys through vast.ai's CLI
  (`vastai`, on the owner's machine; #86); and
  `tools/blender/cleanup_generated.py`, run locally through `run.sh`. Like
  Blender, they are build-time tools and not a gate; their `--dry-run`s,
  which need only Python's standard library, are covered by
  `tests/assets/test_asset_pipeline.gd`, and `vast_session.py`'s runs, against a
  fake vast.ai CLI, by `tests/assets/test_vast_session.gd` (a tool's tests run
  only when that tool changes; see
  [Asset lifecycle](assets.md#the-tests-of-a-tool)). `tests/assets/test_cleanup_generated.gd`
  covers the cleanup's runs with a fake Blender, so in CI too; where Blender is
  installed, the other `tests/assets/test_cleanup_*.gd` scripts clean up a
  scripted messy chest and shrub (#88), square up a scripted leaning box
  (#102) and round up a scripted oval barrel (#126), among others;
  `tools/render_cleanup_review.gd` renders the results for review. The
  runbook is
  [`ASSET_PIPELINE.md`](../ASSET_PIPELINE.md); the licences are in
  [AI pipeline licences](art-direction.md#ai-pipeline-licences).
- **Trees**: [Cosmo Tree Gen](https://github.com/FrogCosmonaut/cosmo_tree_gen)
  1.1.1 (MIT), vendored in `addons/cosmo_tree_gen/`; used at build time by
  `tools/generate_trees.gd` (see [Trees and foliage](trees-and-foliage.md)).
- **Ground**: [Terrain3D](https://github.com/TokisanGames/Terrain3D) 1.1.0
  (MIT), a GDExtension, vendored in `addons/terrain_3d/` (#264; see
  [The ground in the game](world-building.md#the-ground-in-the-game)). The
  [regions](world-building.md#the-grounds-regions) of the continent are built for it
  (#267), and one can [walk on them](world-building.md#a-walk-on-the-continent) (#268), but
  the game itself does not use it yet. `tests/test_terrain3d.gd` checks that it loads and
  works headless.
  - **A Godot upgrade waits for a Terrain3D release that supports the new
    version.** Its release notes name the versions: 1.1.0 supports Godot 4.5 to
    4.8.
  - **What is in the repo** is the part a running game needs, 8 MB of the
    release's 60: the Linux x86_64 binaries (debug for the editor and the gates,
    release for an exported game), the shaders (the ocean mesh loads its
    material from there), the icon and the licence. Left out are the binaries
    for other systems, the C# bindings, the examples, and the editor plugin with
    its brushes and importer: our tools build the ground from scripts. So
    Terrain3D is not in the editor's list of plugins, and needs no enabling
    there. Building the game for another system needs that system's binaries from
    the same release.
  - **To update it**, or to get those files back, take them from the release's
    zip, never by hand. Set the version, and check the names in the zip against
    the patterns:

    ```sh
    V=1.1.0 A=addons/terrain_3d Z=$(mktemp)
    curl -fsSL -o $Z https://github.com/TokisanGames/Terrain3D/releases/download/v$V-stable/Terrain3D_v$V-stable.zip
    sha256sum $Z   # 1.1.0: 51b78bc758f5759cbc8eaaab14e5cf4e8661717e265fdd760f5abf945f15b243
    rm -r $A
    unzip $Z $A/LICENSE.txt "$A/terrain.gdextension*" "$A/bin/libterrain.linux.*" "$A/icons/terrain3d.svg*" "$A/extras/shaders/*"
    ```

    Then read the release notes for changes to the API and the data format, and
    run both gates. Commit the addon as gate 1 leaves it (Godot adds its own
    settings to the icon's `.import` file), together with the new version and
    checksum here and the new version in [`CREDITS.md`](../../CREDITS.md). The
    first release after 1.1.0 is worth taking: it should have the fix for the
    crash on setting `data_directory` in the scene tree (Terrain3D #1072), which
    on 2026-12-23 no release had.
- **glTF**: Godot's own importer, plus the project's editor plugin
  `addons/khr_mesh_quantization/`, which lets it read files that require
  KHR_mesh_quantization (the procedural hair; see
  [Hair and beards](hair.md), #211).
- **Tests**: [GUT](https://github.com/bitwes/Gut) 9.7.1 (MIT), vendored in
  `addons/gut/`. The live-LLM tests (scripts that extend `LlmTest`) are
  skipped in CI and run weekly on the owner's machine instead, from a systemd
  user timer (`tools/run_llm_tests.sh`, `tools/systemd/`), with the `claude`
  CLI logged in there: no API key and no cloud runner. A failure files a `bug`
  issue (decided 2026-12-13; see
  [`CLAUDE.md`](../../CLAUDE.md#tests-that-need-the-runtime-ai)). Locally,
  `tools/run_tests.py` shares the test scripts out over a few Godot
  processes, each with its own `user://` (#181); in CI over a few jobs (#452). The
  tests of an asset tool (`tests/assets/`) run only when that tool changes,
  and approved assets are not tested (#237, #269; see
  [Asset lifecycle](assets.md#tests-and-checks)). The
  gates can run in two worktrees at once (`/work-issues` lanes, #106): each lane
  sets its own `XDG_DATA_HOME`, so its `user://` is its own; see
  [`CLAUDE.md`](../../CLAUDE.md#parallel).

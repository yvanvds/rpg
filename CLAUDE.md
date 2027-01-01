# CLAUDE.md

Working conventions for Claude Code in this repo.

## Project

A personal-experiment 3D RPG in Godot, focused on exploration, crafting and
questing in a high-fantasy world with steampunk accents. Its content is
AI-generated: Claude Code authors the world as data files at build time, and at
play time the game queries an LLM for NPC dialogue, NPC decisions and crafting
judgement.

The design docs are the source of truth for design decisions (#248):

- [`docs/DESIGN.md`](docs/DESIGN.md) is the **overview**: the basic concepts,
  with links. Anything listed there under "Open questions" is not decided yet.
- **Each concept has its own file** under `docs/design/`, listed with the
  conventions in [`docs/design/README.md`](docs/design/README.md). A concept's
  decisions are recorded in its file, in the same change that makes them.
- **A new concept** gets a new file, a line in that index, and a short
  paragraph with a link in `DESIGN.md`.
- **Nothing else goes in `DESIGN.md`**: it changes only when a basic concept
  or an open question changes, or a concept file is added.
- Decisions about character progression go in
  [`docs/design/progression.md`](docs/design/progression.md), in the same way.

[`tests/test_doc_links.gd`](tests/test_doc_links.gd) (gate 2) fails on a dead
link or `#heading` in the docs, and on a script that names a `docs/` file that
doesn't exist.

## Workflow

### Issues first

- All work starts as a GitHub issue, created from the issue templates and
  labelled `feature`, `enhancement`, `bug`, `chore`, `docs` or `blocked`.
- Issues are then worked with `/work-issues`.
- The issues and PRs are the project's record of what was done, when and why.
  Keep changes scoped to their issue; anything else you find becomes a new issue,
  except a visual fault that no player would notice (see below).

### Look and feel before done

Visual work (ground, plants, props, animation, light) isn't done when its
measurable criteria pass (#280).

- **Its issue says in words** how it should look and feel.
- **The worker looks at it in the running game**: at eye level, with the player
  in view, and for movement over a series of frames. Then it compares that with
  what was asked, adjusts, and looks again.
- **Judge as a player would** (#393): at normal distance and speed, in motion. A
  fault that only a measurement or a zoomed-in still shows is not fixed, not
  rendered again and not filed.
- **At most three rounds of adjusting** after the first working version. Then
  finish, with what is still wrong in the PR. A correction the owner asks for
  doesn't count as a round.
- **While adjusting, render only two or three views** that show the problem.
  Render the full set (every race, time of day and preset the issue asks for)
  once before the change and once at the end; if that shows a new fault that a
  player would see, and a round is left, fix it and render the full set again.
  No check is dropped, only repeats (#344).
- **Nobody waits for the continent to see one thing** (#483;
  [A few tiles at a time](docs/design/world-building.md#a-few-tiles-at-a-time)):
  1. **A new tree, rock or plant** is designed and judged in a small scene, by
     day and at night, without a built world:
     `godot scenes/debug/asset_look.tscn -- --show ID`
     ([how](docs/design/trees-and-foliage.md#to-look-at-one-by-day-and-at-night)).
  2. **Where it stands** is tried in the running game, on the one to three
     tiles that show it: `build_trees.py --only x3z3`, and so for each builder
     that has `--only`.
  3. **The whole continent is built once per batch**, when its issues are
     together. The `check_*` tools run there, and what holds for all of it
     ("every pass has one") is checked there. A worker in a batch leaves
     that build to the orchestrator, and says in its report which builders have to run and what to
     check. An issue that is worked alone does it itself, at its end.
- **Measure the cost once, at the end**, on Medium at 1920 x 1080 and with the
  owner's effects (Medium with SDFGI, SSAO, SSIL, SSR, contact shadows, fog and
  FXAA) at 2560 x 1440, while `heavy-run --status` shows no other render. Measure
  flicker only when a film shows it. An issue can ask for more when the result
  would change a decision.
- **It reports what is still visibly wrong in play**, in the PR.
- **The owner writes down faults while playing** (F2), with the place and a
  picture: `tools/playtest_notes.py` lists the open notes, and `--done ID`
  removes one that is handled ([Playtest notes](docs/design/playtest-notes.md)).
- **The owner judges new looks**, and gets an early look: once the first version
  works, make a short film, send its path to the orchestrator (`SendMessage` to
  `main`), and carry on without waiting. Do the tests and docs before the
  polishing, so that the owner's answer can still steer it.

These rules limit polishing and measuring only: every test, check and gate stays.

The bar is in
[Ambition and hardware](docs/design/art-direction.md#ambition-and-hardware) and
[Movement and liveliness](docs/design/player-character.md#movement-and-liveliness).

### Branches

- Integration branch: `main`.

### Gates

Run from the repo root, in this order. `godot` is the standard (non-.NET)
Godot 4.8 binary on `PATH`. All commands are headless and need no display.

1. **Import and script check.** Exits 0 only if every asset is imported and every
   project script (outside `addons/` and any folder with a `.gdignore`) parses:

   ```sh
   tools/check_scripts.py
   ```

   It runs `godot --headless --import`, and when that succeeds, `godot
   --headless --check-only -s` on each script, several at the same time (one
   per core, at most 8). `--import` alone exits 0 even when a script has parse
   errors, which is why the check is part of this gate. It also exits 0 when an
   asset can't be imported, so the gate looks for that itself (#343). The last
   line names every script or asset that failed; their errors are just above it.

2. **Unit tests (GUT).** Runs the game tests, every `test_*.gd` directly in
   `tests/`, and the tests of the asset tools your branch changes (below),
   shared out over a few Godot processes (shards), each with its own
   `user://`; exits non-zero when a test fails, or when a script didn't run
   or ran no tests:

   ```sh
   tools/run_tests.py                      # every change
   tools/run_tests.py --only-tools         # without the game tests, while working on a tool
   tools/run_tests.py --tools all          # every tool's tests: after an upgrade of Blender or Godot
   tools/run_tests.py --list --only-tools  # which tool tests this change runs, and why
   ```

   Run gate 1 first: on a fresh clone with no `.godot/` cache, GUT quits with
   exit code 0 without running any tests, and it skips, with only a warning, a
   test script that fails to parse. `tools/run_tests.py` fails on both, but
   gate 1 is what shows the error.

**Approved assets are not tested** (#269;
[Tests and checks](docs/design/assets.md#tests-and-checks)). An approved asset
is just a file: no test rebuilds it or measures it again, and a new asset
brings no test of its own. Where a test goes:

- **What the game does with an asset** (loading a style, wearing it, hiding it
  under headgear, the `"replaces"` ids, a sidecar's contract, an NPC's sheet)
  is a game test, in `tests/`. It stays cheap: one or two assets, not every one
  on every preset.
- **An asset tool** (`tools/blender/`, `tools/asset_pipeline/`,
  `tools/worldgen/`, the `tools/*.gd` generators and renderers, the triage app,
  the showcases) is tested in `tests/assets/`, on small samples of its own,
  never on the set of approved assets or their data. Its entry in `TOOLS` in
  `tools/run_tests.py` lists its test scripts and the paths it is made of:
  gate 2 and CI run its tests when the change touches one of those. A shared
  helper is in the paths of every tool that uses it. A change to an asset, its
  data or the manifest runs none.
- **A new asset tool** gets an entry in `TOOLS`, or in `WITHOUT_TESTS` when it is
  a trial or is done once its asset is approved.
  [`tests/test_run_tests_py.gd`](tests/test_run_tests_py.gd) fails when a tool
  is in neither, or uses a helper that is not in its paths. A `test_*.gd` that
  is not a game test or in `TOOLS` never runs: gate 2 refuses to start.
- **The whole library** has one test,
  [`tests/test_asset_manifest.gd`](tests/test_asset_manifest.gd), a game test
  that compares the manifest with the list of files and opens no asset.
- **Measuring an asset** (triangles, size, standing on the ground, clipping) is
  done by hand, with `tools/check_asset.gd` (see "Build-time tools").

Measured on the owner's machine (24 cores, so 8 checks at a time, and 12
shards for the game tests, then 4 for the tool tests; Blender installed) with
nothing else running: gate 1 takes about 21 s (93 s with one check after
another, #184), and gate 2 about 40 s with `RPG_SKIP_LLM_TESTS=1` in #239 (93 s on 4
shards), plus the tests of the tools that changed: most tools take a
few seconds, `build_hair` about 25 s, `triage` about 45 s,
and `cleanup` 190 to 230 s. Those of `worldgen` and `world_walk` together take
about 235 s, measured on 2026-12-26 while other work kept about 3 of the 24
cores busy, not alone. In that run the game tests took 64 s and the whole of gate 2
299 s (#359). (Before #269, with the tests of the approved
assets, an asset change took 341 s.)
`tools/run_tests.py` gives the game tests one shard per 2 cores, at most 12,
because each keeps less than half a core busy; the tool tests get one per 6
cores, at most 4, because a Blender shard keeps about 4 busy, and start when
the game tests are done.
The live-LLM tests run after the shards, in one
process with the caller's `user://`; in #181 they added about 235 s. In one
process (`godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`),
the game tests took 1313 s on CI on 2026-12-28. Give a
command that runs gate 2 at least twice these times before cutting it off.

The longest tool tests are the ones that run Blender
(`tests/assets/test_cleanup_*.gd`, 90 to 220 s each) and those that build ground
(`tests/assets/test_worldgen_ground.gd` about 235 s, `test_worldgen_delta.gd` 195 s,
`test_world_walk.gd` 160 s and `test_worldgen_regions.gd` 150 s, in that same run); the game tests' longest
are `tests/test_player_swimming.gd`, about 42 s, `tests/test_conversation.gd`,
about 33 s, and `tests/test_talk_camera_places_village.gd`, about 29 s (the
village walk was one script of about 42 s until #242, which halved it). A run takes at least as long as its
longest script, so split a script that grows past a shard's share (about
30 s for the game tests on 12 shards).
`tools/run_tests.py` deals the scripts out by the times in its `SECONDS`;
each run prints its slowest scripts, timed whole with `before_all()` and
`after_all()`, and the ones far off from `SECONDS`: update it from those.

There is no formatter or linter gate yet.

### CI

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs on every pull
request and on every push to `main`, on `ubuntu-latest`, as five jobs side by
side (#452). CI is red when any of them is:

- **Import and script check**: gate 1.
- **Game tests 1, 2 and 3**: every game test, each in one of the three jobs.
  `tools/run_tests.py --part 1/3` deals them out by its `SECONDS`, as it does the
  shards, and fails, as it does locally, when a test fails or one of the job's
  scripts didn't run or ran no tests. When these jobs get long, first
  update `SECONDS`; then add a number to `part` in the workflow: the number of
  parts is the number of jobs, so no script can be left out.
- **Asset tool tests**: the tests of the tools the change touches, which
  `tools/run_tests.py --list --only-tools` names, against the base branch (a
  pull request) or the commit before (a push). When it names none, the job says
  so and ends: a change to an asset alone runs none. To run every tool's tests
  on a branch anyway, run the workflow by hand (Actions > CI > Run workflow,
  `tool_tests`). CI has no Blender, so the tests that need it skip there: a
  change to such a tool runs them locally.

A job runs its tests in one process (`--shards 1`), one script after another.
What the jobs share, Godot and the import, is in
[`.github/actions/godot-project`](.github/actions/godot-project/action.yml).

**CI keeps the imported assets** between runs (#343), because importing all of
them takes 5 to 8 minutes there (2026-12-28), and what changed about 20 s:

- **What is kept** is only `.godot/imported/`, in a GitHub cache.
  [`tools/ci_import_cache.py`](tools/ci_import_cache.py) makes the key, from the
  assets and from all else that decides on an import (the Godot version, the
  addons, the import scripts, `project.godot`). Without a cache of exactly these
  assets, the latest one of others is the start.
- **A cache can't hide a failure.** Before the import, the tool deletes every
  imported file that it can't show to be this checkout's: when the asset, its
  `.import` file or the imported file itself changed, or the asset is gone. An
  asset that reads other files (a `.gltf`, a `.glb` with its textures beside it)
  is imported in every run. Then Godot imports what is missing, and gate 1 and
  the tests run as they do without a cache.
- **Who saves**: only the job "Import and script check", when gate 1 passed. A pull
  request's cache is its own; the one of a run on `main` is there for every pull
  request, so the run on `main` after a merge imports new assets once more.
- **One asset at a time** (`editor/import/use_multiple_threads=false`, only in
  CI's own import step): with Godot's default, on a runner's 4 cores, the
  compression of the `high_quality` textures gets one thread. The textures it
  makes are the same, in about half the time.
- **Size**: 700 to 900 MB each (2026-12-28), of the 10 GB that GitHub keeps; it drops the
  ones not used for longest. To import everything anew, delete them:
  `gh cache list --key imported-`, then `gh cache delete ID`.

A job is stopped after 30 minutes. On 2026-12-28 the longest of them, one of the
game tests', took 8.5 minutes, and 15.5 when it had to import everything; gate 1
took 3 and 11.

Each job with tests prints its slowest scripts, and those far off from `SECONDS`:
update it from the game tests' jobs, not from tool tests that skip there. The
Godot version CI uses is pinned in that file's `GODOT_VERSION`; when the
project moves to a new Godot version, change it there and in
[`docs/design/tech.md`](docs/design/tech.md) together.

### Tests that need the runtime AI

Tests that call the real `claude` CLI cannot run in CI. Such a test script
extends `LlmTest` ([`tests/llm_test.gd`](tests/llm_test.gd)) instead of
`GutTest`, which skips the whole script when `claude` is not on `PATH`, or when
`RPG_SKIP_LLM_TESTS` is set to anything other than empty or `0`. CI sets
`RPG_SKIP_LLM_TESTS=1`; set it locally to skip them too.

The script must say `extends LlmTest` literally: the weekly run finds the live
tests with a grep for that line, and
[`tests/test_run_llm_tests_sh.gd`](tests/test_run_llm_tests_sh.gd) fails when
the grep and Godot's inheritance disagree.

The live tests run **weekly on the owner's machine**, through a systemd user
timer, against the `claude` CLI that is logged in there.
[`tools/run_llm_tests.sh`](tools/run_llm_tests.sh) fetches `origin/main`, tests
it in a persistent worktree under `~/.cache/rpg-llm-tests/` (never the main
checkout), and logs to `.llm-test-runs/` (gitignored). It skips when
`origin/main` hasn't moved since its last run. On a failure it files a `bug`
issue titled `[Bug]: Weekly live-LLM tests failed on <sha>`, or comments on the
open one.

- Run it by hand: `tools/run_llm_tests.sh` (add `--force` to test a commit
  that was already tested).
- Install the timer: `tools/systemd/install.sh`. Remove it:
  `tools/systemd/install.sh --uninstall`. Check it:
  `systemctl --user list-timers rpg-llm-tests.timer`; read the last run with
  `journalctl --user -u rpg-llm-tests.service`.

### Parallel

`/work-issues` may run independent issues at the same time, each lane in its
own worktree, `~/.cache/work-issues/rpg/lane-<x>` on branch `wi/lane-<x>`
(`<x>` is the lane's letter). Measured in #106.

- max-lanes: 2
- Setup (new lane): none. The lane's first gate 1 imports the whole project
  into its own `.godot/` in about 6 s, so the cache is not copied from the
  main checkout. That first import prints "Cannot open file …fontdata" and
  theme errors, because the theme loads before the fonts are imported; they
  are harmless, and the next run doesn't print them.
- Setup (every batch): none; gate 1 reimports what changed.
- Load (measured again in #239): with both gates running in two lanes at
  once, each lane took 72 to 75 s (gate 1 26 to 28 s, gate 2 about 46 s on
  its 12 shards), against about 65 s for one checkout alone; on 4, 6 and 8
  shards gate 2 took 95, 68 and 59 s there, about as long as alone. The load
  average peaked near 10 on 24 cores, at least 35 GB of the 61 GB of memory
  stayed available, and no test failed under it. With every Blender test in
  (#184; now only the tests of a tool that changed), each lane took about
  385 s, the load average peaked near 46 and at least 17 GB stayed available. Don't raise `--jobs`
  or `--shards` in a lane.
- Memory: 8G for gate 2, or both gates; 15G when the tests of `worldgen`
  and `world_walk` run too. Reserve what the job needs with
  `heavy-run --mem`, not more: a worker waits for all it reserves. Peaks are
  from `~/.cache/heavy-run/log.tsv` (2026-12-23 to 26, #344, #359); update a figure
  when a job outgrows it.

  | Job | Peak | Reserve |
  |---|---|---|
  | Gate 2, or both gates in one command | 7.9 GB | 8G |
  | The same, with the tests of `worldgen` and `world_walk` | 14.1 GB | 15G |
  | Gate 1 alone | 6.5 GB | 7G |
  | One render, film or timing of a small scene in Godot | 3.4 GB (97 %) | 3G |
  | The same of the built world, at 2560 x 1440 | 6.8 GB | 7G |
  | One or a few GUT scripts | 2.3 GB (97 %) | 2G; 5G for the worldgen tools |
  | `godot --headless --import` | 3.0 GB | 3G |
  | `build_detailed_props.py` | 6.5 GB | 7G |
  | Other Blender builds | mostly under 3 GB | 3G, or as measured |
  | `build_trees.py`, all forests | 11.3 GB | 12G |
  | `build_trees.py --only`, one to three tiles | 9.1 GB | 10G |
  | `build_groves.py`, with or without `--only` | 5.8 GB | 7G |
  | `build_regions.py` | 7.4 GB | 8G |
  | `build_rocks.py`, `build_wonders.py` | 3.8 GB | 5G |
  | `build_meadows.py` | 5.3 GB | 6G |
  | `build_fields.py` | 0.5 GB | 1G |
  | `build_towns.py` | 0.4 GB with 13 houses | 2G |
  | `build_water.py` | 1.9 GB | 3G |
  | `build_ground.py`, whole continent | 14.9 GB before #304 (once 24.9, with more at once) | 18G |
  | The same with `--jobs 3` | 10.2 GB | 13G |

  - Run both gates in one command, so that you queue once:
    `heavy-run --mem 8G -- bash -c "tools/check_scripts.py && tools/run_tests.py"`.
  - Jobs side by side in one command: add them up.
  - Don't put a render in the gates' reservation: it would wait for 8G.
  - This changes only what is reserved: every test and check still runs.
- The graphics card: only one world is rendered at a time, over all lanes, and
  none while the owner plays (#530). The card has 8 GB, one world takes about 4,
  and `heavy-run` doesn't count that memory. So everything that draws, under
  `xvfb-run` or in a window, runs as
  `flock ~/.cache/work-issues/rpg/gpu.lock heavy-run --mem … -- …`.
- Env for parallel runs, in every command:
  `XDG_DATA_HOME=$HOME/.cache/work-issues/rpg/xdg-data/lane-<x>`,
  `RPG_SKIP_LLM_TESTS=1` and
  `RPG_ASSET_DATA=${RPG_ASSET_DATA:-<main checkout>/asset_runs}`.
  - `XDG_DATA_HOME` gives each lane its own `user://`, which nearly every
    test writes to at fixed paths: Godot on Linux keeps user data under
    `$XDG_DATA_HOME/godot/app_userdata/rpg/`, and `tools/run_tests.py` gives
    each of its shards a directory under `$XDG_DATA_HOME/rpg-gate2/`
    ([`tests/test_user_data_isolation.gd`](tests/test_user_data_isolation.gd)
    checks it). It must be absolute (Godot ignores a relative one), outside
    the worktree (Godot would import it, and `git status` would show it) and
    not under `/tmp` (the `claude` CLI never loads a `CLAUDE.md` there, so
    the live isolation test would pass vacuously). A tool's output
    that defaults to `user://` (`render_walk_look_test.gd`,
    `render_tree_review.gd`) lands there too, so give the owner that path.
  - `RPG_SKIP_LLM_TESTS=1`: gate 2 in a lane skips the live-LLM tests, as
    CI does. Run in parallel, they would double the calls on the owner's
    quota, and one asserts on frame gaps that a loaded machine doesn't
    guarantee. The weekly run covers them. A change to the runtime AI runs
    its own `*_live.gd` files one at a time, with `RPG_SKIP_LLM_TESTS=0`.
  - `RPG_ASSET_DATA`: the raw outputs of the asset pipeline are gitignored,
    so a new worktree has none. Lanes use the owner's data directory, by
    default the main checkout's `asset_runs/`.
- Isolation: besides `user://`, tests write only to per-run temporary
  directories (`tempfile` in the Blender scripts), never to a fixed `/tmp`
  path or the real `~/.cache` (`tests/assets/test_vast_session.gd` points
  `RPG_VAST_STATE`, and `HOME` where a run could write there, at its
  scratch directory). `tools/run_tests.py` itself keeps its shards' user data
  and logs under `~/.cache/rpg-gate2/` when `XDG_DATA_HOME` is not set, and
  `tools/check_scripts.py` gives each check a temporary `user://`.
  Nothing listens on a port.
  Renders use `xvfb-run -a`, which picks a free display; the gates need
  none. A headless import only reads `~/.config/godot/`. Lanes never use
  `~/.cache/rpg-llm-tests/`, the weekly run's worktree.
- One lane for the asset pipeline: issues that rent a GPU, use a live
  vast.ai session or write raw outputs to `$RPG_ASSET_DATA` go in one lane,
  in order, and never run in parallel with each other. There is one vast.ai
  session at a time: `vast_session.py up` refuses while an instance
  labelled `rpg-asset-pipeline` exists, and its state is the machine-wide
  `~/.cache/rpg-asset-pipeline/vast_session/`. That lane is also the only
  writer of `$RPG_ASSET_DATA`; other lanes only read it. While the instance
  works, the lane waits on the remote job, not on the machine: it keeps no
  Godot, Blender or `xvfb-run` process running locally, runs the heavy local
  steps (cleanup, renders, gates) after fetching the results, and ends the
  session with `vast_session.py down` as soon as the issue no longer needs
  the instance.

## Language and engine

- Godot 4.x (standard, non-.NET build).
- GDScript. Do not use C#.

## Build-time tools

Some assets are generated by scripts and **committed**: Godot scripts in
`tools/*.gd` (e.g. `tools/generate_props.gd`) and Blender scripts in
`tools/blender/*.py`. Every generated asset is listed, with its tool and its
status (`draft` or `approved`), in
[`tools/asset_manifest.json`](tools/asset_manifest.json); see
[Asset lifecycle](docs/design/assets.md). (The UI theme files that
`tools/build_ui_theme.gd` writes are not assets in this sense; see "UI".)

- **Build only the asset you're working on**, and commit only its files.
  Every asset tool takes `--only ID` (repeatable), `--all` and `--force`
  (after `--` for the Godot ones). Without a target it builds only the
  assets that are missing or `draft` in the manifest; it refuses to
  overwrite an `approved` asset without `--force`. For example:

  ```sh
  godot --headless -s tools/generate_props.gd -- --only amulet
  xvfb-run -a godot --path . -s tools/render_item_icons.gd -- --only amulet
  xvfb-run -a godot --path . -s tools/render_npc_portraits.gd -- --only marta
  tools/blender/run.sh tools/blender/build_placeholder_gear.py --only staff
  tools/blender/run.sh tools/blender/fit_gear.py --all --force   # refit every piece after a base-body change
  godot --headless --import
  ```

- **Never regenerate an approved asset** unless its issue says to (that is
  what `--force` is for). Derived files (gear fitting, icons, portraits)
  may be rebuilt with `--force` from an approved asset when what they
  depend on changes.
- A tool adds each new file it writes to the manifest as `draft`. When
  you're satisfied with an asset you built, after checking its renders by
  eye, edit its entries to `approved` in the same commit; no tool approves.
- **Never hand-edit generated output.**
- **Check a new or rebuilt asset by hand** before you approve it, beside looking
  at its renders, and after a change to the base body check everything worn on it.
  It measures the sidecar, the triangles, the size, standing on the ground and
  clipping, and exits 1 on a problem
  ([The check by hand](docs/design/assets.md#the-check-by-hand), #269):

  ```sh
  godot --headless -s tools/check_asset.gd -- --only hair_topknot --only boiler
  godot --headless -s tools/check_asset.gd -- --worn   # gear, hair and beards: about 2 minutes
  ```

  Don't write a test for the asset. A change to the **tool** runs that tool's
  tests in gate 2 (see "Gates").
- **Blender** (4.2 LTS or newer, with the MPFB extension) is a build-time
  dependency, **not a gate**: CI never runs it, and the game never needs it.
  Run a Blender script headless through the wrapper, which checks the version:

  ```sh
  tools/blender/run.sh tools/blender/smoke_mpfb.py
  ```

  Scripts take their settings from code or data files, never from a
  hand-edited `.blend`. Versions, the MPFB install and the asset licences are
  in [`docs/design/tech.md`](docs/design/tech.md).
- **Python is allowed only under `tools/`**, because Blender's API and the AI
  asset pipeline are Python-only, and the world map tool needs numpy. The game
  itself stays GDScript.
- **The world map** (#245): one command builds the coarse map of the
  continent (height, biomes, water, features, settlements) and its previews from
  [`data/world/layout.json`](data/world/layout.json) into `world_build/`
  (gitignored). It needs numpy and Pillow, and takes about 12 s (2026-12-26, with
  other work on 1 to 2 cores):

  ```sh
  tools/worldgen/build_world.py          # layers, previews and summary.txt
  tools/worldgen/build_world.py --docs   # and world_overview.jpg and world_features.jpg in docs/images/
  ```

  After a change to the layout, look at the previews, run
  `tools/worldgen/check_world.py` on the result, build it with `--docs`,
  and commit those images with the layout. The overview shows the roads only when the detailed
  ground (below) is built with the same settlements, so build that first. The built world is output: no gate
  builds or measures it
  ([Terrain and other built worlds](docs/design/assets.md#terrain-and-other-built-worlds)). The spec's format is in
  [`docs/design/world-building.md`](docs/design/world-building.md#the-layout-spec).
- **The detailed ground** (#265): `tools/worldgen/build_ground.py` erodes that
  map into the ground of the whole continent, a height every 2 m, with its brooks
  (#291, set in [`data/world/streams.json`](data/world/streams.json)) and its roads (#382, set in
  [`data/world/roads.json`](data/world/roads.json)), in 9 to 14
  minutes and up to 16 GB of memory (measured before #304; with `--jobs 3`, on
  2026-12-26, 13 minutes and 10.2 GB, or 3 to 4 when only the settlements, the brooks or the roads changed;
  `--only x3z3` for one tile). Run
  `tools/worldgen/check_ground.py` on the result, and look at
  `world_build/ground/relief.jpg`. It needs Landlab, in a virtual environment
  outside the repo; the setup is in
  [`docs/design/world-building.md`](docs/design/world-building.md#the-detailed-ground).
- **The small lakes** (#443): `build_ground.py` presses them into that ground last, from
  [`data/world/small_lakes.json`](data/world/small_lakes.json), so after a change to them build the ground and everything below again, in the order of
  this list. `tools/worldgen/find_small_lakes.py` finds places for them, and `tools/worldgen/walk_lakes.gd` sends the real player through them. See
  [The small lakes](docs/design/world-building.md#the-small-lakes).
- **A few tiles of the world** (#483): `build_ground.py`, `build_trees.py`, `build_groves.py`, `build_regions.py`, `build_rocks.py`, `build_wonders.py`, `build_fields.py` and
  `build_meadows.py` take `--only x3z3` (repeatable). They build those tiles in the world that is there, the same as a build of all would, and leave the others. The densest tile takes 50 s for
  the trees, 33 s for the trees of the open land and 5 to 18 s for each of the others, against 4 minutes and 20 to 100 s for the whole continent (2026-12-30, with other work on 4 to 8 cores; so are the
  times below that have no date). Only the builder whose settings changed has to run for a try. A lane without a world copies one first: `cp -a --reflink=auto <main checkout>/world_build .`
  What a tile can't know, such as which trees of a forest are the rare ones, and why `build_world.py` and `build_water.py` have no `--only`, is in
  [A few tiles at a time](docs/design/world-building.md#a-few-tiles-at-a-time). The whole continent is built once per batch, in the order of this list.
- **The trees** (#408): `tools/worldgen/build_trees.py` places those of the forests on that ground, by
  [`data/world/forests.json`](data/world/forests.json), in 4 to 6 minutes and up to 11.5 GB for all forests. After new models or textures
  run `godot --headless --import` first, or it stops at its last step and says so. Run it after `build_ground.py` and before `build_regions.py`, because the ground is painted
  by the parts of the forest (#424): so after a change to the trees or the parts, build the regions again too. The same goes for the land round the settlements in the forests (#442), which it lays out by
  [`data/world/clearings.json`](data/world/clearings.json). A new kind also needs its pictures from afar
  (`tools/render_tree_pictures.gd`). See [The trees](docs/design/world-building.md#the-trees).
- **The trees of the open land** (#414): `tools/worldgen/build_groves.py` adds small woods, rows, orchards and groups to those of the forests, by
  [`data/world/groves.json`](data/world/groves.json), in about 45 s and up to 6 GB of memory; check them with
  `tools/worldgen/check_groves.py`. Run it after every `build_trees.py`, before all that comes after the trees.
  See [The trees of the open land](docs/design/world-building.md#the-trees-of-the-open-land).
- **The rocks** outside the forests (#417): `tools/worldgen/build_rocks.py` lays them on that ground, by
  [`data/world/rocks.json`](data/world/rocks.json), in about 100 s and up to 4 GB of memory; check them with `tools/worldgen/check_rocks.py`. Run it after `build_ground.py`
  and `build_trees.py`: they keep clear of the roads, the water, the settlements and the forests that have trees, so run it again when one of
  those changes. See [The rocks](docs/design/world-building.md#the-rocks).
- **The mushrooms, the crystals and the ice** (#419): `tools/worldgen/build_wonders.py` places them between those, by
  [`data/world/wonders.json`](data/world/wonders.json), in about a minute and up to 3.5 GB of memory; check them with `tools/worldgen/check_wonders.py`. Run it after `build_trees.py` and `build_rocks.py`, and again when one of those
  changes: brackets grow on the trunks. See [Mushrooms, crystals and ice](docs/design/world-building.md#mushrooms-crystals-and-ice).
- **The fields round the towns** (#496): `tools/worldgen/build_fields.py` lays them out between all that is there, with their hedges, footpaths, stiles and barns, by [`data/world/farmland.json`](data/world/farmland.json), in about 30 s and 0.5 GB of memory. Run it after the ground, the trees,
  the groves, the rocks and the wonders, and again when one of those changes; and after it always `build_regions.py` and `build_meadows.py`, which take the fields along. `tools/worldgen/walk_fields.gd` sends the real player along every footpath. Only a town with an entry there has fields. See
  [The farmland](docs/design/world-building.md#the-farmland).
- **The houses of the towns** (#493): `tools/worldgen/build_towns.py` puts them on the ground that is there, by a file for each town in [`data/world/towns/`](data/world/towns/honeywell.json), in about 5 s, and 4 s more for each house that is new or was built again. Run it after the ground, the water, the trees, the groves, the rocks,
  the wonders and the fields, and again when one of those, a town's file or a house in `assets/houses/` changed. Only when it says that what is dug changed, run `build_regions.py` and `build_meadows.py` after it, in that order. `tools/worldgen/walk_towns.gd` sends the real player to every door, in, up the stair, down into a cellar and out. Only a town with such a file has houses. See
  [The towns](docs/design/world-building.md#the-towns).
- **The meadows** (#416): `tools/worldgen/build_meadows.py` lays out the parts of the open land, with their flowers, and puts its bushes and hedges there, by
  [`data/world/meadows.json`](data/world/meadows.json), in about 20 s and up to 5.5 GB of memory. Run it last of all, after the trees, the rocks, the wonders and the fields: the bushes keep clear of those, of the roads, the water and the settlements. After a change to what flowers in a part, how
  much or how high its grass is, nothing needs to be built: the game reads that itself. See [The meadows](docs/design/world-building.md#the-meadows).
- **The ground's regions** (#267): `tools/worldgen/build_regions.py` then turns
  that ground, with the parts of the forests, into Terrain3D's painted files, in `world_build/terrain/`, in about 40 s and up to 7.5 GB of memory; check them with `godot --headless -s tools/worldgen/check_regions.gd`. What lies
  where is set in [`data/world/ground_causes.json`](data/world/ground_causes.json);
  `tools/worldgen/preview_causes.py` draws the causes (#306). The
  textures are generated assets, which **the owner approves**; see
  [The ground's regions](docs/design/world-building.md#the-grounds-regions).
- **The water and the walk** (#268): `tools/worldgen/build_water.py` makes the lakes,
  rivers and brooks for that ground, in 60 to 85 s (2026-12-26, with other work on
  3 to 8 cores), and checks that they fit. Then
  `godot --path . scenes/debug/world_walk.tscn -- --at mirrormere` walks on the
  continent, from any place of the layout or `x,z`; see
  [A walk on the continent](docs/design/world-building.md#a-walk-on-the-continent).
  [The game itself](docs/design/world-building.md#the-game-on-the-continent) is played on that
  world too (#378); the village is started by hand, with `godot scenes/world/village.tscn`.
- **The AI asset pipeline** (`tools/asset_pipeline/`, prompt batches in
  `asset_batches/`) runs on a rented GPU, following the runbook
  [`docs/ASSET_PIPELINE.md`](docs/ASSET_PIPELINE.md). **Rent a GPU or spend
  money only within a budget and a maximum duration the owner approved for
  that session** (e.g. "sampler_07 plus its 3D, max $5, max 4 h"), and only
  through `tools/asset_pipeline/vast_session.py up --budget USD --max-hours
  H`, which keeps the guard rails: the price cap, the credit floor, the
  machine checks, the dead-man switch on the instance and
  destroy-on-every-exit (see the runbook's "Unattended sessions"). If the work needs more, stop and ask.
  **Before renting, check the vast.ai credit** (`vast_session.py status`
  prints it; `up` refuses on its own too): if it is below $5, or below the
  session's budget, stop and ask the owner to top up first. Never top up
  yourself.
  End every session with `vast_session.py down`. The vast.ai API key stays
  on the owner's machine: never read it, and never put it in the repo, a
  log or the conversation. `--dry-run` needs neither key nor money. Its raw outputs
  (`asset_runs/`) are never committed; only the assets
  `tools/blender/cleanup_generated.py` writes to `assets/generated/` are.

## Asset licensing

The repo is **public**, so every committed asset must be redistributable.
[`LICENSING.md`](LICENSING.md) says what falls under which licence.

- **What we make ourselves** (`data/`, and art made for this project) is
  **CC BY-NC-SA 4.0**, with a `CREDITS.md` row for art. The code is GPLv3.
- **For the assets of others, CC0 is preferred**, and what we make from a CC0
  scan stays CC0.
- **CC BY and CC BY-NC are allowed**, provided a row is added to [`CREDITS.md`](CREDITS.md) in
  the **same commit** as the asset.
- **Fonts may also be SIL OFL** (in `assets/fonts/`, with the licence text and
  a `CREDITS.md` row).
- **Never commit assets whose licence forbids redistribution** (e.g. raw Mixamo
  files).

## UI

The UI follows the Brass & Vellum design system
([`design_system/README.md`](design_system/README.md)), mapped into Godot as
described in [`docs/design/ui.md`](docs/design/ui.md).

- **No raw values in UI code.** Never write a colour literal (`Color(...)`,
  `Color.RED`, `"#rrggbb"`) or a colour or font-size theme override in a UI
  script or scene. Use the default theme (type variations such as `TitleMD`,
  `IronButton` and `ListRow`) and the `UiTokens` constants. If something is
  missing, add a token to `design_system/tokens.json` (or a style to the
  theme builder) and rerun `tools/build_ui_theme.gd`.
- Build screens from the components in `scripts/ui/components/`
  (`BvWindow`, `BvSlot`, `BvTooltip`, `BvList`…; see
  [`docs/design/ui.md`](docs/design/ui.md)). Don't style a screen by hand.
- Every new UI file must pass the "no raw values" lint
  ([`tests/test_ui_lint.gd`](tests/test_ui_lint.gd)). It scans every script
  and scene under `scenes/ui/`, `scripts/ui/`, `scenes/debug/` and
  `scripts/debug/`, so put UI files there. A UI file that has to live
  elsewhere goes in its `EXTRA_FILES`. Don't add to its `EXCEPTIONS` (the
  theme machinery and the debug tools that aren't game UI) to get a screen
  past the lint.
- Never hand-edit `scripts/ui/ui_tokens.gd`, `ui/theme/brass_vellum.tres` or
  `assets/ui/icons/`. They're generated:

  ```sh
  godot --headless -s tools/build_ui_theme.gd && godot --headless --import
  ```

## Runtime data stays out of git

Never commit save files, NPC memory files or any other per-player runtime data.

## Runtime AI integration

All runtime AI integration must follow
[AI proposes, engine disposes](docs/design/runtime-ai.md#ai-proposes-engine-disposes): the
LLM returns structured JSON proposals, and the engine validates every action
against the real game rules and state before applying it. The LLM never mutates
game state directly.

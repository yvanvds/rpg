#!/usr/bin/env python3
"""Gate 2 (CLAUDE.md, "Gates"): runs the GUT test scripts under tests/, in a
few Godot processes (shards) at the same time (#181).

    tools/run_tests.py                 # the game tests, and the tests of the asset tools you changed
    tools/run_tests.py --tools build_hair,queue   # and these tools' tests instead (or: all, none)
    tools/run_tests.py --only-tools    # without the game tests, while working on a tool
    tools/run_tests.py --shards 1      # in one process at a time, one script after another
    tools/run_tests.py --list          # print which shard runs which script
    tools/run_tests.py --part 2/3      # the second of three parts of the game tests, as one of CI's jobs

- **The game tests** are every tests/test_*.gd: they run every time, as one
  unsharded GUT run does (-gdir=res://tests).
- **The tool tests**, every tests/assets/test_*.gd, test the asset tools (#237,
  #269). Each belongs to a tool in TOOLS below, and runs only when that tool
  changed: when the change touches one of the tool's paths, or the script itself.
  A helper that several tools use is in the paths of each. A change to an asset,
  or a new one, runs none: an approved asset is just a file, which
  tests/test_asset_manifest.gd (a game test) finds in the manifest, and
  tools/check_asset.gd measures by hand before it is approved.
- **The change** is what differs from where this branch left origin/main (or
  main): commits, uncommitted edits and new files. --base REF compares with
  another commit. CI (.github/workflows/ci.yml) chooses with the same code. Where
  there is nothing to compare with, every tool's tests run. What a tool stands on
  outside the repo is no change either: after an upgrade of Blender or Godot, run
  them with --tools all.
- **CI's jobs** each run one part of the game tests (--part, #452), dealt out by
  SECONDS as the shards are. Every job deals out all the scripts and takes its
  own part, so together the parts have each script once.
- A test script anywhere else under tests/, or in tests/assets/ but in no tool,
  would never run: the run refuses to start.

It runs each script in one shard. It exits 0 only when every process exits 0 and
reports every script it was given, with no failing test and at least one test in
each script. So a missing import cache, a script that doesn't parse (GUT skips
both, and exits 0) and a shard that crashes or runs nothing all fail the gate.

- **Live-LLM tests** (scripts that extend LlmTest, tests/llm_test.gd) run when
  `claude` is on PATH and RPG_SKIP_LLM_TESTS is unset, empty or 0: in a
  process of their own, after the shards, so that no two call `claude` at
  once and nothing else loads the machine while they check its timing. That
  process keeps the caller's user://, as in an unsharded run.
  Otherwise they go in the shards, where they skip themselves.
- **user://**: nearly every test writes to fixed paths there, so each shard
  gets its own XDG_DATA_HOME, emptied first: <base>/rpg-gate2/<checkout>/<shard>,
  where <base> is $XDG_DATA_HOME (a /work-issues lane's) when that is an
  absolute path, else ~/.cache. It must not be in the checkout (Godot would
  import it) or under /tmp (the `claude` CLI loads no CLAUDE.md there, so the
  live isolation test would pass vacuously). Each process's output (<shard>.log),
  JUnit results (<shard>.xml) and script times (<shard>.times) are kept beside
  them until the next run. --verbose prints the output too, as it comes: CI's
  files are gone when a job ends, also when it is stopped because a test hangs.
- **Shards**: by default one per GAME_CORES_PER_SHARD cores for the game tests,
  at most GAME_MAX_SHARDS; then, once they are done, one per
  TOOL_CORES_PER_SHARD cores for the tool tests, at most TOOL_MAX_SHARDS, as
  those run Blender. So two lanes can run this at once (#239). The scripts are
  dealt out by SECONDS, the longest first, the same way every time, and each
  shard runs its own longest first. A run takes at least as long as its longest
  script, so split one that outgrows a shard's share.
- **Script times**: a GUT hook, tools/gut_script_times.gd, times each script
  whole, before_all() and after_all() included, which the JUnit results leave
  out (#233). The run prints the slowest scripts, and the ones whose time is
  far from what SECONDS says: update SECONDS from those.

Exit code: 0 when every test passed, 1 when a test or a shard failed, 2 when
the run could not start (bad usage, no Godot, another run active in this
checkout).
"""

import argparse
import fcntl
import hashlib
import os
import re
import shutil
import signal
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

PROG = "run_tests.py"
REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))

# How many shards a run has by default: one per so many cores, at most so
# many. A shard of game tests keeps less than half a core busy, and on 12 the
# longest script, alone in its shard, is what the run waits for (#239). A
# shard that cleans models up in Blender (the tool tests) keeps about 4 busy.
GAME_CORES_PER_SHARD = 2
GAME_MAX_SHARDS = 12
TOOL_CORES_PER_SHARD = 6
TOOL_MAX_SHARDS = 4

TESTS_DIR = "tests"
TOOL_TESTS_DIR = "tests/assets"

# What several tools use: a change to one runs the tests of each of them.
BATCHES = ["tools/asset_pipeline/batch.py", "tools/asset_pipeline/kinds.json", "tools/asset_pipeline/styles.json"]
BLENDER = ["tools/blender/run.sh"]
MANIFEST_GD = ["tools/asset_manifest.gd"]
MANIFEST_PY = ["tools/blender/asset_manifest.py"]
CLEANUP = ["tools/blender/cleanup_generated.py", "tools/blender/sample_dense_glb.py",
           "tests/fixtures/asset_batches/cleanup_sample.json", *BATCHES, *BLENDER, *MANIFEST_PY]
QUEUE = ["tools/asset_pipeline/asset_queue.py", "tools/asset_pipeline/review_tags.json",
         "tools/asset_pipeline/timings.json", "tests/fixtures/asset_batches/two_images.json", *BATCHES, *MANIFEST_PY]

# The asset tools that have tests (#269): each one's test scripts, in
# tests/assets/, and the paths it is made of, from the repo root: a file, a
# directory (all that is in it) or a pattern (* stays within a directory). They
# are the tool's own code, the helpers it uses and its tests' samples; never the
# assets it made, nor the data they are made from, as those are not tested, nor
# the game's code, which the game tests cover. A new tool with tests gets an
# entry here; one without goes in WITHOUT_TESTS.
# tests/test_run_tests_py.gd checks that every path names a file, and that no
# tool, and no helper a tool imports, is left out.
TOOLS = {
    "asset_manifest": {
        "tests": ["test_asset_tools.gd"],
        "paths": [*MANIFEST_GD, *MANIFEST_PY, "tools/generate_props.gd", "tools/render_item_icons.gd", "tools/studio_sky.gd"],
    },
    "check_asset": {
        "tests": ["test_check_asset.gd"],
        "paths": ["tools/check_asset.gd", "tools/asset_checks.gd", "tools/gear_clipping.gd", "tools/render_hair.gd",
                  "tools/generate_trees.gd", "tools/tree_wonders.gd", "tools/tree_machines.gd", "tools/windharp_shape.gd", "addons/cosmo_tree_gen",
                  "tools/asset_pipeline/kinds.json", "tools/asset_pipeline/review_tags.json", *MANIFEST_GD],
    },
    "blender": {
        "tests": ["test_blender_run_sh.gd"],
        "paths": ["tools/blender/smoke_mpfb.py", *BLENDER],
    },
    "build_base_body": {
        "tests": ["test_build_base_body.gd"],
        "paths": ["tools/blender/build_base_body.py", "tools/blender/glb_quantize.py", *BLENDER, *MANIFEST_PY],
    },
    "build_skin": {
        "tests": ["test_build_skin.gd"],
        "paths": ["tools/blender/build_skin.py", "tools/blender/skin_*.py", "tools/blender/build_base_body.py",
                  "tools/blender/glb_quantize.py", *BLENDER, *MANIFEST_PY],
    },
    "build_dryad": {
        "tests": ["test_build_dryad.gd"],
        "paths": ["tools/blender/build_dryad.py", "tools/blender/build_skin.py", "tools/blender/skin_*.py",
                  "tools/blender/build_base_body.py", "tools/blender/glb_quantize.py", *BLENDER, *MANIFEST_PY],
    },
    "build_underwear": {
        "tests": ["test_build_underwear.gd", "test_build_underwear_sets.gd"],
        "paths": ["tools/blender/build_underwear.py", "tools/blender/build_underwear_sets.py", "tools/blender/fit_gear.py",
                  "tools/blender/build_base_body.py",
                  "tools/blender/build_placeholder_gear.py", "tools/blender/build_skin.py", "tools/blender/skin_*.py",
                  "tools/blender/glb_quantize.py", *BLENDER, *MANIFEST_PY],
    },
    "build_hair": {
        "tests": ["test_build_hair.gd"],
        "paths": ["tools/blender/build_hair.py", "tools/blender/hair_*.py", "tools/blender/glb_quantize.py",
                  "tools/blender/build_base_body.py", "tools/blender/fit_gear.py", "tests/fixtures/hair",
                  "tests/assets/cleanup_test.gd", *BLENDER, *MANIFEST_PY],
    },
    "render_hair": {
        "tests": ["test_render_hair.gd"],
        "paths": ["tools/render_hair.gd"],
    },
    "generate_trees": {
        "tests": ["test_trees.gd"],
        "paths": ["tools/generate_trees.gd", "tools/tree_wonders.gd", "tools/tree_machines.gd", "tools/windharp_shape.gd", "addons/cosmo_tree_gen",
                  "tests/fixtures/trees", *MANIFEST_GD],
    },
    "gpu_rental": {
        "tests": ["test_vast_session.gd"],
        "paths": ["tools/asset_pipeline/vast_session.py", "tools/asset_pipeline/fake_vast.py",
                  "tools/asset_pipeline/deadman.sh", "tools/asset_pipeline/instance_check.sh",
                  "tools/asset_pipeline/memcheck.sh"],
    },
    "pipeline": {
        "tests": ["test_asset_pipeline.gd"],
        "paths": ["tools/asset_pipeline/contact_sheet.py", "tools/asset_pipeline/cut_out.py",
                  "tools/asset_pipeline/finish_textures.py", "tools/asset_pipeline/generate_images.py",
                  "tools/asset_pipeline/images_to_3d.py", "tools/asset_pipeline/setup_instance.sh",
                  "tools/blender/cleanup_generated.py", "asset_runs/.gdignore",
                  "tests/fixtures/asset_batches/broken_batch.json", "tests/fixtures/asset_batches/framing_check.json",
                  "tests/fixtures/asset_batches/two_images.json",
                  # The first batches, its samples: records, which don't change.
                  "asset_batches/hair_01.json", "asset_batches/test3d_01.json", "asset_batches/test3d_02.json",
                  "asset_batches/trees_01.json", *BATCHES, *MANIFEST_PY],
    },
    "cull": {
        "tests": ["test_asset_cull.gd"],
        "paths": ["tools/asset_pipeline/cull.py", "tools/asset_pipeline/contact_sheet.py", *BATCHES],
    },
    "queue": {
        "tests": ["test_asset_queue.gd", "test_asset_queue_estimate.gd"],
        "paths": ["tools/asset_pipeline/generate_images.py", "tests/fixtures/asset_logs", *QUEUE],
    },
    "cleanup": {
        "tests": ["test_cleanup_garments.gd", "test_cleanup_generated.gd", "test_cleanup_props.gd",
                  "test_cleanup_shadows.gd", "test_cleanup_shapes.gd"],
        "paths": ["tests/assets/cleanup_test.gd", *CLEANUP],
    },
    "render_cleanup_review": {
        "tests": ["test_render_cleanup_review.gd"],
        "paths": ["tools/render_cleanup_review.gd", "tests/assets/detailed_prop_sample.gd"],
    },
    "triage": {
        "tests": ["test_asset_triage.gd", "test_triage_sh.gd"],
        "paths": ["triage", "scenes/debug/asset_triage.tscn", "scripts/debug/asset_triage*.gd",
                  "tools/render_cleanup_review.gd", "tests/assets/detailed_prop_sample.gd", *QUEUE, *CLEANUP],
    },
    "worldgen": {
        "tests": ["test_worldgen.gd", "test_worldgen_delta.gd", "test_worldgen_ground.gd", "test_worldgen_regions.gd",
                  "test_worldgen_causes.gd", "test_worldgen_beds.gd", "test_worldgen_torrents.gd", "test_worldgen_rapids.gd", "test_worldgen_roads.gd", "test_worldgen_climbs.gd", "test_worldgen_lakes.gd", "test_worldgen_trees.gd",
                  "test_worldgen_trees_parts.gd", "test_worldgen_trees_borders.gd", "test_worldgen_trees_clearings.gd", "test_worldgen_trees_fallen.gd", "test_worldgen_trees_rare.gd", "test_worldgen_trees_magical.gd", "test_worldgen_trees_forsaken.gd", "test_worldgen_trees_settings.gd", "test_worldgen_trees_shapes.gd", "test_worldgen_trees_ways.gd", "test_worldgen_trees_lakes.gd", "test_worldgen_trees_tiles.gd", "test_worldgen_rocks.gd", "test_worldgen_wonders.gd", "test_worldgen_meadows.gd", "test_worldgen_groves.gd", "test_worldgen_fields.gd", "test_worldgen_towns.gd", "test_worldgen_town_plan.gd", "test_engine_errors.gd"],
        "paths": ["tests/assets/worldgen_trees_test.gd", "tools/worldgen/*.py", "tools/worldgen/*.gd", "tools/worldgen/requirements.txt", "tests/fixtures/worldgen",
                  "scripts/world/ground_mix.gd", "data/world/ground_mix.json", "data/world/ground_causes.json",
                  "data/world/streams.json", "data/world/beds_and_banks.json", "data/world/roads.json", "data/world/climbs.json", "data/world/small_lakes.json", "data/world/caves.json", "data/world/root_bridges.json",
                  # What finished.py and finish_trees.gd write for, and by.
                  "scripts/world/tree_field.gd", "scripts/world/hollow_trees.gd", "scripts/world/fallen_field.gd", "data/world/fallen.json", "scripts/world/rock_field.gd", "data/world/rocks.json", "assets/rocks/sizes.json",
                  "scripts/world/wonder_field.gd", "scripts/world/guard_tree.gd", "scripts/world/sign_tree.gd", "scripts/world/umbrella_tree.gd", "scripts/world/rest_plant.gd", "scripts/world/bed_bush.gd", "scripts/world/kettle_gourd.gd", "scripts/world/wind_thistle.gd", "scripts/world/day_lamp.gd", "scripts/world/wild_hedge.gd", "scripts/world/brass_label.gd", "data/world/wonders.json", "data/world/guard_trees.json", "data/world/resting_places.json", "assets/wonders/sizes.json", "scripts/world/forest_parts.gd", "scripts/world/leaf_palette.gd", "data/world/leaf_palettes.json", "scripts/world/procedural_tree.gd", "scripts/world/meadows.gd", "data/world/meadows.json",
                  "scripts/world/farmland.gd", "scripts/world/farm_things.gd", "scripts/world/crop_field.gd", "data/world/farmland.json",
                  "scripts/world/towns.gd", "scripts/world/town_house.gd", "scripts/world/town_plot.gd", "scripts/world/town_grass.gd", "tools/houses/*.gd", "tools/plots/*.gd", "scripts/world/plot.gd", "scripts/world/plot_gate.gd", "scripts/world/hand_words.gd", "scenes/world/hand_words.gdshader", "scripts/world/cut_words.gd"],
    },
    "generate_houses": {
        "tests": ["test_generate_houses.gd", "test_houses_drawn.gd"],
        "paths": ["tools/generate_houses.gd", "tools/houses/*.gd", "scripts/world/house.gd", "scripts/interaction/ladder.gd", "scripts/interaction/ladder_shape.gd", "scripts/world/house_door.gd", "scripts/world/house_vane.gd", "scripts/world/hearth_fire.gd", "scripts/world/town_records.gd", "scripts/world/sign_tree.gd", "scripts/world/hand_words.gd", "scenes/world/hand_words.gdshader", "scripts/world/cut_words.gd", *MANIFEST_GD],
    },
    "house_look": {
        "tests": ["test_house_look.gd"],
        "paths": ["scenes/debug/house_look.tscn", "scripts/debug/house_look.gd", "scripts/debug/exact_view.gd", "scripts/world/look_grass.gd", "tools/houses/*.gd", "tools/plots/*.gd", "tools/worldgen/built_regions.gd"],
    },
    "plots": {
        "tests": ["test_plot_looks.gd", "test_plot_structures.gd", "test_plots.gd"],
        "paths": ["tools/plots/*.gd", "tools/plots/compare_plots.py", "tests/assets/sample_barn.gd", "tools/houses/*.gd", "scripts/world/plot.gd", "scripts/world/plot_gate.gd", "scripts/world/bees.gd", "scripts/world/sun_hive.gd", "scripts/world/hive_guest.gd", "scripts/world/walking_leg.gd", "scripts/world/mill_sails.gd", "scripts/world/clock_hands.gd", "scripts/world/lap_clock.gd", "scripts/world/lap_run.gd", "scenes/world/steam_burst.gdshader", "scripts/world/hand_words.gd", "scenes/world/hand_words.gdshader", "scripts/world/cut_words.gd", "scripts/world/town_records.gd", "scripts/world/house_door.gd", "scripts/world/sign_tree.gd"],
    },
    "town_families": {
        "tests": ["test_town_families.gd"],
        "paths": ["tools/town_families.py"],
    },
    "gpu_time": {
        "tests": ["test_gpu_time.gd"],
        "paths": ["tools/gpu_time.gd"],
    },
    "asset_look": {
        "tests": ["test_asset_look.gd"],
        "paths": ["scenes/debug/asset_look.tscn", "scripts/debug/asset_look.gd", "scripts/world/sun_cycle.gd", "scripts/world/ember_lights.gd", "scripts/world/lamp_glow.gd", "scenes/world/lamp_*.gdshader*", "scripts/world/wonder_field.gd", "scripts/world/fire_light.gd", "scenes/world/bush_fire.gdshader", "scripts/world/guard_tree.gd", "scripts/world/sign_tree.gd", "scripts/world/umbrella_tree.gd", "scripts/world/rest_plant.gd", "scripts/world/bed_bush.gd", "scripts/world/kettle_gourd.gd", "scripts/world/wind_thistle.gd", "scripts/world/day_lamp.gd", "scripts/world/wild_hedge.gd", "scripts/world/brass_label.gd", "scenes/world/umbrella_leaf.gdshader", "scenes/world/bed_*.gdshader*", "scenes/world/made_plant.gdshader", "scenes/world/steam.gdshader", "scenes/world/bubbles.gdshader", "scripts/world/guard_dust.gd", "scenes/world/guard_*.gdshader",
                  "scripts/world/procedural_tree.gd", "tools/worldgen/built_regions.gd"],
    },
    "world_walk": {
        "tests": ["test_world_walk.gd"],
        "paths": ["scenes/debug/world_walk.tscn", "scripts/debug/world_walk.gd", "scripts/debug/exact_view.gd", "tests/ui_keys.gd", "tools/measure_world_walk.gd", "tools/gpu_time.gd",
                  "scripts/world/ground_height.gd", "scripts/world/water_level.gd", "scenes/world/water.gdshader", "scenes/world/water_material.tres", "scenes/world/brook_material.tres",
                  "scripts/world/brook_water.gd", "scripts/world/brook_stones.gd", "scenes/world/brook_stone.gdshader", "scenes/world/brook_stone_material.tres",
                  "scenes/world/sea.gdshader", "scenes/world/sea_colour.gdshaderinc", "scenes/world/sea_material.tres",
                  "scenes/world/ground_depth.gdshaderinc", "scenes/world/sea_swell.gdshaderinc", "scenes/world/sea_ripples.gdshaderinc",
                  "scenes/world/light_on_bed.gdshaderinc", "scenes/shaders/cloud_cover.gdshaderinc", "scenes/shaders/rain.gdshaderinc",
                  "scripts/world/underwater_view.gd", "scenes/world/underwater_view.tscn", "scenes/world/underwater.gdshader",
                  "scenes/world/motes.gdshader", "scenes/world/mote.tres",
                  "tools/worldgen/built_regions.gd", "tools/worldgen/built_water.gd",
                  "scripts/world/caves.gd", "scripts/world/cave.gd", "scripts/world/cave_shape.gd", "scripts/world/root_bridges.gd", "data/world/root_bridges.json",
                  "scripts/debug/ground_places.gd", "scenes/world/ground.gdshader", "tools/ground_flicker.gd",
                  "scripts/world/ground_mix.gd", "data/world/ground_mix.json",
                  "assets/ground/ground_material.tres", "assets/ground/ground_textures.tres",
                  "scenes/world/ground_variation.gdshaderinc", "scenes/world/grass.gdshader", "scenes/world/grass_tufts.glsl",
                  "scripts/world/grass_field.gd", "scripts/world/grass_map.gd", "scripts/world/grass_meshes.gd",
                  "scripts/world/gpu_lists.gd", "scripts/world/strewn_field.gd", "scripts/world/strewn_meshes.gd", "scenes/world/strewn.gdshader",
                  "data/world/strewn.json",
                  "scripts/world/plant_field.gd", "scenes/world/plant.gdshader", "assets/plants/plants.tres", "data/world/undergrowth.json",
                  "scripts/world/meadow_field.gd", "scripts/world/meadows.gd", "data/world/meadows.json",
                  "scripts/world/farmland.gd", "scripts/world/farm_things.gd", "scripts/world/crop_field.gd", "data/world/farmland.json", "scenes/world/crops.glsl", "assets/plants/crops.tres",
                  "scripts/world/water_plant_field.gd", "scripts/world/shores.gd", "scripts/world/shore_map.gd", "scenes/world/water_plant.gdshader",
                  "assets/plants/water_plants.tres", "data/world/water_plants.json",
                  "scripts/world/tree_field.gd", "scripts/world/hollow_trees.gd", "scripts/world/fallen_field.gd", "scenes/world/fallen.gdshader", "scripts/world/rock_field.gd", "scenes/world/rock*.gdshader*",
                  "scripts/world/wonder_field.gd", "scripts/world/guard_tree.gd", "scripts/world/guard_dust.gd", "scenes/world/guard_*.gdshader", "scenes/world/mushroom.gdshader", "scenes/world/crystal.gdshader", "scenes/world/ice.gdshader", "scenes/world/halo.gdshader", "scenes/world/bush_fire.gdshader", "scenes/world/wet_ground.gdshader", "scripts/world/fire_light.gd", "scripts/world/forest_parts.gd", "scripts/world/tree_lists.gd", "scripts/world/lists_near.gd", "scenes/world/trees.glsl", "scenes/world/tree_far.gdshader",
                  "scenes/shaders/canopy.gdshaderinc", "tests/small_forest.gd",
                  "scripts/world/ground_tracks.gd", "scripts/world/footfalls.gd", "scripts/world/foot_puffs.gd",
                  "scenes/world/ground_tracks.gdshaderinc", "scenes/world/tracks.glsl", "scenes/world/tracks_smaller.glsl",
                  "scenes/world/foot_puff.gdshader",
                  "scripts/world/wind.gd", "data/world/wind.json", "scripts/world/loose_ground.gd", "scripts/world/blown_veils.gd",
                  "scenes/world/ground_loose.gdshaderinc", "scenes/world/blown_veil.gdshader"],
    },
    "asset_showcase": {
        "tests": ["test_asset_showcase.gd"],
        "paths": ["scenes/debug/asset_showcase.tscn", "scripts/debug/asset_showcase.gd"],
    },
    "gear_fitting": {
        "tests": ["test_gear_fitting_debug.gd"],
        "paths": ["scenes/debug/gear_fitting.tscn", "scripts/debug/gear_fitting.gd"],
    },
}
# The asset tools without tests: each made assets that are approved, or was a
# trial. What one makes is checked by hand (tools/check_asset.gd, its renders).
WITHOUT_TESTS = [
    "tools/build_base_body_idle.gd",
    "tools/desert_shapes.gd",
    "tools/mage_shapes.gd",
    "tools/guard_shapes.gd",
    "tools/roadside_shapes.gd",
    "tools/rest_shapes.gd",
    "tools/failed_shapes.gd",
    "tools/garden_shapes.gd",
    "tools/generate_crop_textures.py",
    "tools/generate_crops.gd",
    "tools/generate_desert_textures.py",
    "tools/generate_farm_textures.py",
    "tools/generate_farm_things.gd",
    "tools/generate_fallen.gd",
    "tools/generate_fallen_scans.py",
    "tools/generate_rocks.gd",
    "tools/generate_rock_scans.py",
    "tools/generate_rock_shapes.py",
    "tools/generate_root_bridges.gd",
    "tools/root_bridge_shape.gd",
    "tools/generate_garden_plants.gd",
    "tools/generate_grounds.py",
    "tools/generate_house_textures.py",
    "tools/generate_machine_textures.py",
    "tools/generate_plant_textures.py",
    "tools/generate_plants.gd",
    "tools/generate_tree_scans.py",
    "tools/generate_water_plant_textures.py",
    "tools/generate_water_plants.gd",
    "tools/generate_wonder_textures.py",
    "tools/generate_wonders.gd",
    "tools/render_cave_look.gd",
    "tools/render_climb_look_test.gd",
    "tools/render_dryads.gd",
    "tools/render_face_look_test.gd",
    "tools/render_forest.gd",
    "tools/render_gaze_look_test.gd",
    "tools/render_grounds.gd",
    "tools/render_leaf_colours.gd",
    "tools/render_light_review.gd",
    "tools/render_loose_ground.gd",
    "tools/render_night_look.gd",
    "tools/render_npc_portraits.gd",
    "tools/render_skin.gd",
    "tools/render_sky_look.gd",
    "tools/render_tracks.gd",
    "tools/render_tree_pictures.gd",
    "tools/render_tree_review.gd",
    "tools/render_swim_look_test.gd",
    "tools/render_underwater.gd",
    "tools/render_underwear.gd",
    "tools/render_walk_look_test.gd",
    "tools/render_wet_look_test.gd",
    "tools/blender/build_detailed_props.py",
    "tools/trials",
    "tools/worldgen/experiments",
]

# About how long the scripts of 3 s or more take in a sharded run, whole
# (before_all() and after_all() included), to share them out evenly; every
# other script counts as DEFAULT_SECONDS. Only the balance depends on these.
# Each run prints its slowest scripts, and the ones far off from these:
# update them from that.
DEFAULT_SECONDS = 1
SECONDS = {
    # The game tests.
    "tests/test_base_body.gd": 10,
    "tests/test_base_body_village.gd": 8,
    "tests/test_bees.gd": 2,
    "tests/test_cave_shape.gd": 2,
    "tests/test_caves.gd": 29,
    "tests/test_character_creator.gd": 23,
    "tests/test_character_creator_village.gd": 33,
    "tests/test_character_face.gd": 5,
    "tests/test_character_gear.gd": 19,
    "tests/test_character_races.gd": 3,
    "tests/test_check_scripts_py.gd": 29,
    "tests/test_continent.gd": 90,
    "tests/test_ci_import_cache_py.gd": 16,
    "tests/test_claude_cli_provider.gd": 5,
    "tests/test_conversation.gd": 33,
    "tests/test_fallen_field.gd": 16,
    "tests/test_fallen_solid.gd": 17,
    "tests/test_rock_field.gd": 8,
    "tests/test_rocks_solid.gd": 36,
    "tests/test_wonder_field.gd": 24,
    "tests/test_wonders_solid.gd": 73,
    "tests/test_gardens_solid.gd": 13,
    "tests/test_water_trees.gd": 12,
    "tests/test_talking_bush_continent.gd": 28,
    "tests/test_guard_trees.gd": 33,
    "tests/test_roadside_trees.gd": 60,
    "tests/test_resting_places.gd": 40,
    "tests/test_nearly_garden.gd": 25,
    "tests/test_conversation_dialogue.gd": 8,
    "tests/test_crafting_village.gd": 5,
    "tests/test_dryads.gd": 6,
    "tests/test_equipment_village.gd": 4,
    "tests/test_even_motion.gd": 15,
    "tests/test_face_life_village.gd": 14,
    "tests/test_gaze_village.gd": 22,
    "tests/test_foot_ground.gd": 14,
    "tests/test_ground_tracks.gd": 25,
    "tests/test_game_settings.gd": 4,
    "tests/test_giants.gd": 17,
    "tests/test_hearing_village.gd": 37,
    "tests/test_house.gd": 20,
    "tests/test_house_gnome.gd": 32,
    "tests/test_house_ladder.gd": 19,
    "tests/test_house_walk.gd": 17,
    "tests/test_lake_plot_walk.gd": 16,
    "tests/test_museum.gd": 1,
    "tests/test_museum_walk.gd": 19,
    "tests/test_plot.gd": 4,
    "tests/test_plot_walk.gd": 20,
    "tests/test_punctual.gd": 44,
    "tests/test_lap_clock.gd": 14,
    "tests/test_race_jumps.gd": 41,
    "tests/test_race_track.gd": 27,
    "tests/test_race_stand.gd": 22,
    "tests/test_hud_village.gd": 3,
    "tests/test_inventory_recipe_book_village.gd": 5,
    "tests/test_hollow_trees.gd": 41,
    "tests/test_magical_trees.gd": 20,
    "tests/test_wound_and_machine_trees.gd": 26,
    "tests/test_items_village.gd": 16,
    "tests/test_journal_village.gd": 4,
    "tests/test_lantern.gd": 18,
    "tests/test_lantern_oaks.gd": 22,
    "tests/test_law_village.gd": 6,
    "tests/test_loose_ground.gd": 11,
    "tests/test_npc_bodies_village.gd": 11,
    "tests/test_penance_village.gd": 5,
    "tests/test_player_climbing.gd": 26,
    "tests/test_player_climbing_stops.gd": 12,
    "tests/test_player_controller.gd": 34,
    "tests/test_player_steps.gd": 7,
    "tests/test_player_swimming.gd": 44,
    "tests/test_playtest_notes.gd": 10,
    "tests/test_quests_village.gd": 15,
    "tests/test_root_bridges.gd": 13,
    "tests/test_run_tests_py.gd": 18,
    "tests/test_save_game.gd": 13,
    "tests/test_settings_village.gd": 3,
    "tests/test_volume.gd": 10,
    "tests/test_talk_camera_even_village.gd": 16,
    "tests/test_talk_camera_places_village.gd": 29,
    "tests/test_talk_camera_village.gd": 24,
    "tests/test_talk_step.gd": 19,
    "tests/test_talk_step_village.gd": 29,
    "tests/test_theft_village.gd": 7,
    "tests/test_tree_field.gd": 40,
    "tests/test_tree_shapes.gd": 13,
    "tests/test_village.gd": 5,
    "tests/test_village_npc_day.gd": 25,
    "tests/test_village_npcs.gd": 23,
    "tests/test_village_walk.gd": 23,
    "tests/test_village_walk_from_workshop.gd": 18,
    "tests/test_weather.gd": 8,
    "tests/test_workbench_village.gd": 5,
    "tests/test_world_events_village.gd": 5,
    # The tool tests.
    "tests/assets/test_asset_pipeline.gd": 5,
    "tests/assets/test_asset_queue.gd": 5,
    "tests/assets/test_asset_queue_estimate.gd": 4,
    "tests/assets/test_asset_triage.gd": 45,
    "tests/assets/test_build_base_body.gd": 3,
    "tests/assets/test_build_hair.gd": 23,
    "tests/assets/test_build_underwear.gd": 4,
    "tests/assets/test_build_underwear_sets.gd": 4,
    "tests/assets/test_check_asset.gd": 57,
    "tests/assets/test_cleanup_garments.gd": 140,
    "tests/assets/test_cleanup_generated.gd": 3,
    "tests/assets/test_cleanup_props.gd": 170,
    "tests/assets/test_cleanup_shadows.gd": 120,
    "tests/assets/test_cleanup_shapes.gd": 195,
    "tests/assets/test_generate_houses.gd": 175,
    "tests/assets/test_house_look.gd": 99,
    "tests/assets/test_houses_drawn.gd": 9,
    "tests/assets/test_plot_looks.gd": 4,
    "tests/assets/test_plot_structures.gd": 5, "tests/assets/test_plots.gd": 36,
    "tests/assets/test_vast_session.gd": 15,
    "tests/assets/test_worldgen.gd": 16,
    "tests/assets/test_worldgen_causes.gd": 16,
    "tests/assets/test_worldgen_beds.gd": 26,
    "tests/assets/test_worldgen_delta.gd": 196,
    "tests/assets/test_worldgen_ground.gd": 233,
    "tests/assets/test_worldgen_regions.gd": 74,
    "tests/assets/test_worldgen_rapids.gd": 8,
    "tests/assets/test_worldgen_roads.gd": 110,
    "tests/assets/test_worldgen_climbs.gd": 105,
    "tests/assets/test_worldgen_lakes.gd": 120,
    "tests/assets/test_worldgen_torrents.gd": 10,
    "tests/assets/test_worldgen_trees.gd": 55,
    "tests/assets/test_worldgen_trees_parts.gd": 65,
    "tests/assets/test_worldgen_trees_borders.gd": 75,
    "tests/assets/test_worldgen_trees_clearings.gd": 30,
    "tests/assets/test_worldgen_trees_fallen.gd": 70,
    "tests/assets/test_worldgen_trees_rare.gd": 110,
    "tests/assets/test_worldgen_trees_magical.gd": 50,
    "tests/assets/test_worldgen_trees_forsaken.gd": 40,
    "tests/assets/test_worldgen_trees_settings.gd": 30,
    "tests/assets/test_worldgen_trees_shapes.gd": 40,
    "tests/assets/test_worldgen_trees_ways.gd": 30,
    "tests/assets/test_worldgen_trees_lakes.gd": 40,
    "tests/assets/test_worldgen_trees_tiles.gd": 40,
    "tests/assets/test_worldgen_rocks.gd": 45,
    "tests/assets/test_worldgen_wonders.gd": 70,
    "tests/assets/test_worldgen_meadows.gd": 40,
    "tests/assets/test_worldgen_groves.gd": 120,
    "tests/assets/test_worldgen_fields.gd": 33,
    "tests/test_farmland.gd": 30,
    "tests/test_towns.gd": 30,
    "tests/test_towns_near.gd": 40,
    "tests/test_towns_cellar.gd": 30,
    "tests/assets/test_worldgen_towns.gd": 25,
    "tests/assets/test_worldgen_town_plan.gd": 65,
    "tests/assets/test_engine_errors.gd": 1,
    "tests/test_towns_plots.gd": 40,
    "tests/assets/test_world_walk.gd": 240,
}

# The same rule as tools/run_llm_tests.sh --list and tests/llm_test.gd.
LLM_TEST = re.compile(r"^extends[ \t]+LlmTest([ \t]|$)", re.MULTILINE)
SKIP_LLM = "RPG_SKIP_LLM_TESTS"
LIVE = "live"

TIMES_HOOK = "res://tools/gut_script_times.gd"
TIMES_ENV = "RPG_GATE2_TIMES"

LOG_TAIL_LINES = 40
SLOWEST = 10
# A script is reported as off when its time and its SECONDS differ by more
# than this, and by more than half of SECONDS (a loaded machine is slower).
OFF_SECONDS = 15


def fail(message):
    print(f"{PROG}: {message}", file=sys.stderr)
    sys.exit(2)


def test_scripts():
    """(game, tool, neither): every test_*.gd under tests/, as paths from the
    repo root, sorted. The game tests are tests/test_*.gd, which GUT's
    -gdir=res://tests finds; the tool tests the scripts of tests/assets/ that a
    tool in TOOLS has; any other is neither, and would never run."""
    owned = {f"{TOOL_TESTS_DIR}/{script}" for tool in TOOLS.values() for script in tool["tests"]}
    game, tool, neither = [], [], []
    for folder, folders, names in os.walk(os.path.join(REPO, TESTS_DIR)):
        folders[:] = [name for name in folders if not name.startswith(".")]
        for name in names:
            if name.startswith("test_") and name.endswith(".gd"):
                path = os.path.relpath(os.path.join(folder, name), REPO)
                (game if os.path.dirname(path) == TESTS_DIR else tool if path in owned else neither).append(path)
    return sorted(game), sorted(tool), sorted(neither)


def matches(spec, path):
    """Whether [path] is what [spec], one of a tool's paths, names: the file, a
    file in the directory, or one that fits the pattern."""
    pattern = "[^/]*".join(re.escape(part) for part in spec.split("*"))
    return re.fullmatch(pattern + "(/.*)?", path) is not None


def git(*args):
    """What git prints, as lines, or None when it fails."""
    try:
        result = subprocess.run(["git", "-c", "core.quotepath=off", *args], cwd=REPO, capture_output=True, text=True)
    except OSError:
        return None
    return result.stdout.splitlines() if result.returncode == 0 else None


def changed_paths(base=None):
    """The paths that differ from [base], or by default from where this branch
    left origin/main (or main): committed, uncommitted and new files, a moved
    file under both its names. None when there is nothing to compare with."""
    for ref in [base] if base else ["origin/main", "main"]:
        commit = git("rev-parse", "--verify", "--quiet", ref + "^{commit}")
        if commit:
            # Without a common ancestor (CI's shallow clone), [ref] itself.
            start = git("merge-base", commit[0], "HEAD") or commit
            changed = git("diff", "--name-only", "--no-renames", start[0], "--")
            new = git("ls-files", "--others", "--exclude-standard")
            if changed is not None and new is not None:
                return changed + new
    if base:
        fail(f"git knows no commit {base} to compare with")
    return None


def tests_of_change(changed):
    """{tool: (its test scripts to run, the first path that asks for them)} for
    the [changed] paths: all of a tool's when one of its paths changed, else
    those that changed themselves."""
    chosen = {}
    for name, tool in TOOLS.items():
        scripts = [f"{TOOL_TESTS_DIR}/{script}" for script in tool["tests"]]
        touched = [path for path in changed if any(matches(spec, path) for spec in tool["paths"])]
        if not touched:
            scripts = touched = [script for script in scripts if script in changed]
        if touched:
            chosen[name] = (scripts, touched[0])
    return chosen


def choose_tools(which, base=None):
    """The tool tests to run for --tools [which] and --base [base], and why, as
    lines to print."""
    every = {name: [f"{TOOL_TESTS_DIR}/{script}" for script in tool["tests"]] for name, tool in TOOLS.items()}
    reasons = []
    if which == "changed":
        changed = changed_paths(base)
        if changed is None:
            chosen = every
            reasons.append("no commit to compare with: every tool's tests run")
        else:
            of_change = tests_of_change(changed)
            chosen = {name: scripts for name, (scripts, _) in of_change.items()}
            reasons += [f"{path} changed: the tests of {name} run" for name, (_, path) in of_change.items()]
            if not chosen:
                reasons.append("no asset tool changed: no tool tests run")
    elif which in ("all", "none"):
        chosen = every if which == "all" else {}
    else:
        names = which.split(",")
        unknown = [name for name in names if name not in TOOLS]
        if unknown:
            fail(f"no tool {', '.join(unknown)}; --tools takes all, none, changed or any of {', '.join(TOOLS)}")
        chosen = {name: every[name] for name in names}
    return sorted({script for scripts in chosen.values() for script in scripts}), reasons


def is_llm_test(script):
    with open(os.path.join(REPO, script), encoding="utf-8") as f:
        return LLM_TEST.search(f.read()) is not None


def llm_tests_run():
    """Whether LlmTest scripts run rather than skip themselves (LlmTest.skip_reason())."""
    return os.environ.get(SKIP_LLM, "") in ("", "0") and shutil.which("claude") is not None


def default_shards(tools=False):
    """How many shards the game tests have by default here, or with [tools] the
    tool tests: by the cores this process may use."""
    per, most = (TOOL_CORES_PER_SHARD, TOOL_MAX_SHARDS) if tools else (GAME_CORES_PER_SHARD, GAME_MAX_SHARDS)
    return max(1, min(most, len(os.sched_getaffinity(0)) // per))


def deal(scripts, count):
    """[scripts] dealt out over [count] shards: the longest first, each to the
    shard with the least to do. Each shard runs its own longest first too, so
    the slow Blender scripts always run at the same time, and take about as
    long, however the rest are dealt (#233: test_build_hair.gd took 196 s or
    246 s, depending on what ran beside it)."""
    shards = [[] for _ in range(count)]
    load = [0] * count
    for script in sorted(scripts, key=lambda s: (-SECONDS.get(s, DEFAULT_SECONDS), s)):
        least = load.index(min(load))
        shards[least].append(script)
        load[least] += SECONDS.get(script, DEFAULT_SECONDS)
    return [shard for shard in shards if shard]


def part_of(scripts, part):
    """The scripts of [part], (I, N): the I-th of the N parts that all of [scripts]
    are dealt out in, the same way whoever asks."""
    number, count = part
    parts = deal(scripts, count)
    if number > len(parts):
        fail(f"part {number}/{count} of the {len(scripts)} game test scripts has none")
    return parts[number - 1]


def plan(count, tool_tests, with_game=True, part=(1, 1)):
    """({shard: its scripts} for the game tests, the same for [tool_tests], which
    run after them, the scripts of the live process, which runs last). [count] is
    the most shards at a time, or None for the default; [part] the part of the
    game tests to run, as (I, N)."""
    game, tool, neither = test_scripts()
    if neither:
        fail(f"no tests/test_*.gd, and in no tool's tests (TOOLS in tools/{PROG}), so never run: " + ", ".join(neither))
    game = part_of(game, part) if with_game else []
    live = [script for script in game if is_llm_test(script)] if llm_tests_run() else []
    game_shards = deal([script for script in game if script not in live], count or default_shards())
    tool_shards = deal([script for script in tool if script in tool_tests], count or default_shards(True))
    return ({f"shard-{i}": shard for i, shard in enumerate(game_shards, 1)},
            {f"tools-{i}": shard for i, shard in enumerate(tool_shards, 1)}, live)


def data_dir():
    """This checkout's own directory for the shards' user data and logs."""
    base = os.environ.get("XDG_DATA_HOME", "")
    if not os.path.isabs(base):
        base = os.path.join(os.path.expanduser("~"), ".cache")
    checkout = f"{os.path.basename(REPO)}-{hashlib.sha256(REPO.encode()).hexdigest()[:8]}"
    path = os.path.realpath(os.path.join(base, "rpg-gate2", checkout))
    for parent, why in ((REPO, "in the checkout: Godot would import it"),
                        ("/tmp", "under /tmp, where the live isolation test would pass vacuously")):
        if os.path.commonpath([path, parent]) == parent:
            fail(f"the tests' user data would go to {path}, {why}; set XDG_DATA_HOME elsewhere")
    return path


class Run:
    """One Godot process that runs [scripts], with its own user://, or with
    the caller's when [own_user_data] is false."""

    def __init__(self, name, scripts, godot, data, lock, own_user_data=True):
        self.name, self.scripts = name, scripts
        self.log = os.path.join(data, name + ".log")
        self.xml = os.path.join(data, name + ".xml")
        self.times_file = os.path.join(data, name + ".times")
        self.seconds = None
        self.printed = 0
        self.started = time.monotonic()
        env = dict(os.environ, **{TIMES_ENV: self.times_file})
        if own_user_data:
            env["XDG_DATA_HOME"] = os.path.join(data, name)
            os.makedirs(env["XDG_DATA_HOME"])
        with open(self.log, "w") as log:
            # It holds the lock too: while a process of a killed run is
            # alive, no other run may empty its directory.
            self.process = subprocess.Popen(
                [godot, "--headless", "-s", "addons/gut/gut_cmdln.gd", "-gconfig=", "-gdisable_colors", "-gexit",
                 "-gtest=" + ",".join("res://" + script for script in scripts), "-gjunit_xml_file=" + self.xml,
                 "-gpre_run_script=" + TIMES_HOOK],
                cwd=REPO, env=env, stdin=subprocess.DEVNULL, stdout=log,
                stderr=subprocess.STDOUT, start_new_session=True, pass_fds=[lock])

    def done(self):
        if self.seconds is None and self.process.poll() is not None:
            self.seconds = time.monotonic() - self.started
        return self.seconds is not None

    def print_new(self):
        """Prints what the process has written since the last time."""
        with open(self.log, "rb") as log:
            log.seek(self.printed)
            new = log.read()
        self.printed += len(new)
        sys.stdout.flush()
        sys.stdout.buffer.write(new)
        sys.stdout.buffer.flush()

    def stop(self):
        if self.process.poll() is None:
            os.killpg(self.process.pid, signal.SIGKILL)
            self.process.wait()

    def whole_times(self):
        """{script: seconds} as tools/gut_script_times.gd wrote them, an
        inner test class's added to its script's; empty without the file."""
        times = {}
        try:
            with open(self.times_file) as f:
                lines = f.read().splitlines()
        except OSError:
            return times
        for line in lines:
            match = re.fullmatch(r"(\d+(?:\.\d*)?)\tres://(.+)", line)
            if match:
                times[match[2]] = times.get(match[2], 0.0) + float(match[1])
        return times

    def check(self, may_skip):
        """Reads the results; returns what is wrong with them, as lines.
        Only the scripts in [may_skip] may have run no tests."""
        self.tests, self.pending, self.times = 0, 0, {}
        problems = []
        try:
            suites = ET.parse(self.xml).getroot().findall("testsuite")
        except (OSError, ET.ParseError) as error:
            suites = []
            problems.append(f"no results: {error}")
        reported = []
        for suite in suites:
            # An inner test class is reported as <script>.<class>.
            script = re.sub(r"\.gd\..*$", ".gd", suite.get("name").replace("res://", ""))
            cases = suite.findall("testcase")
            if script not in reported:
                reported.append(script)
                self.times[script] = 0.0
            self.tests += len(cases)
            self.times[script] += sum(float(case.get("time", 0)) for case in cases)
            self.pending += sum(1 for case in cases if case.get("status") == "pending")
            if not cases and script not in may_skip:
                problems.append(f"{script}: ran no tests")
            for case in cases:
                if case.get("status") == "fail" or case.find("failure") is not None:
                    text = (case.findtext("failure") or "").strip()
                    problems.append(f"{script}: {case.get('name')}: FAILED" + (f"\n    {text}" if text else ""))
        if suites:
            problems += [f"{script}: did not run (does it parse? run gate 1)" for script in self.scripts
                         if script not in reported]
            problems += [f"{script}: ran, but is not one of this shard's" for script in reported
                         if script not in self.scripts]
        # The JUnit times are the tests' alone; the hook's include the
        # script's before_all() and after_all().
        self.times.update((script, seconds) for script, seconds in self.whole_times().items()
                          if script in self.times)
        if self.process.returncode != 0 or (not self.tests and not set(self.scripts) <= set(may_skip)):
            problems.append(f"Godot exited with {self.process.returncode} after {self.tests} tests; "
                            f"the end of {self.log}:")
            with open(self.log, errors="replace") as log:
                problems += ["  | " + line for line in log.read().splitlines()[-LOG_TAIL_LINES:]]
        return problems


def wait(runs, may_skip, verbose):
    """Waits for [runs], printing each one's results as it ends, and with
    [verbose] its output as it comes; returns whether all passed."""
    passed, left = True, list(runs)
    while left:
        ended = [run for run in left if run.done()]
        if verbose:
            for run in left:
                run.print_new()
        for run in ended:
            left.remove(run)
            problems = run.check(may_skip)
            passed = passed and not problems
            print(f"{run.name}: {'FAILED' if problems else 'passed'}: {run.tests} tests in {len(run.scripts)} scripts, "
                  f"{run.pending} pending, {run.seconds:.0f} s", flush=True)
            for problem in problems:
                print("  " + problem, flush=True)
        time.sleep(0.1)
    return passed


def part_argument(text):
    """--part's I/N, as (I, N)."""
    match = re.fullmatch(r"(\d+)/(\d+)", text)
    if not match or not 1 <= int(match[1]) <= int(match[2]):
        raise argparse.ArgumentTypeError(f"{text} is not I/N, with I from 1 to N")
    return int(match[1]), int(match[2])


def main():
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--shards", type=int,
                        help="how many processes at a time to share the scripts over (default here: "
                             f"{default_shards()} for the game tests, then {default_shards(True)} for the tool tests)")
    parser.add_argument("--tools", default="changed", metavar="WHICH",
                        help="whose tests to run: changed (the default: the asset tools this branch changes), all, "
                             "none, or names with commas between them: " + ", ".join(TOOLS))
    parser.add_argument("--only-tools", action="store_true", help="leave the game tests out")
    parser.add_argument("--part", type=part_argument, metavar="I/N",
                        help="only the I-th of N parts of the game tests, as each of CI's jobs runs one")
    parser.add_argument("--base", metavar="REF",
                        help="the commit that says what changed (default: where this branch left origin/main)")
    parser.add_argument("--list", action="store_true", help="print each shard's scripts, and run nothing")
    parser.add_argument("--verbose", action="store_true", help="print each process's output too, as it comes")
    parser.add_argument("--godot", default="godot", help="the Godot to run (default: the one on PATH)")
    args = parser.parse_args()
    if args.shards is not None and args.shards < 1:
        parser.error("--shards must be at least 1")
    if args.part and args.only_tools:
        parser.error("--part is of the game tests, which --only-tools leaves out")
    tool_tests, reasons = choose_tools(args.tools, args.base)
    shards, tools, live = plan(args.shards, tool_tests, not args.only_tools, args.part or (1, 1))
    # Beside --list's output, which CI reads.
    for reason in reasons:
        print(f"{PROG}: {reason}", file=sys.stderr if args.list else sys.stdout, flush=True)
    if args.list:
        for name, scripts in [*shards.items(), *tools.items(), (LIVE, live)]:
            for script in scripts:
                print(f"{name} res://{script}")
        return 0
    if not shards and not tools and not live:
        print(f"{PROG}: PASSED: nothing to run")
        return 0
    if shutil.which(args.godot) is None:
        fail(f"`{args.godot}` is not on PATH")

    data = data_dir()
    os.makedirs(data, exist_ok=True)
    lock = os.open(os.path.join(data, "lock"), os.O_CREAT | os.O_RDWR)
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        fail(f"another run is active in this checkout (it holds {data}/lock)")
    for name in os.listdir(data):
        path = os.path.join(data, name)
        if re.fullmatch(rf"((shard|tools)-\d+|{LIVE})(\.log|\.xml|\.times)?", name):
            shutil.rmtree(path) if os.path.isdir(path) else os.remove(path)

    # A live-LLM test that should run counts as a failure when it skips itself.
    may_skip = set() if live else {script for scripts in shards.values() for script in scripts if is_llm_test(script)}
    started = time.monotonic()
    phases = [f"{sum(map(len, some.values()))} {what} scripts in {len(some)} shard(s)"
              for some, what in ((shards, "game"), (tools, "tool")) if some]
    if live:
        phases.append(f"{len(live)} live-LLM scripts on their own")
    print(f"{PROG}: {', then '.join(phases)}; logs in {data}", flush=True)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    runs = []
    try:
        passed = True
        for some in (shards, tools):
            for name, scripts in some.items():
                runs.append(Run(name, scripts, args.godot, data, lock))
            passed = wait([run for run in runs if run.name in some], may_skip, args.verbose) and passed
        if live:
            runs.append(Run(LIVE, live, args.godot, data, lock, own_user_data=False))
            passed = wait(runs[-1:], may_skip, args.verbose) and passed
    finally:
        for run in runs:
            run.stop()

    times = {script: seconds for run in runs for script, seconds in run.times.items()}
    slowest_first = sorted(times.items(), key=lambda item: -item[1])
    print("slowest: " + ", ".join(f"{script} {seconds:.0f} s" for script, seconds in slowest_first[:SLOWEST]))
    off = [f"{script} {seconds:.0f} s (SECONDS: {listed})" for script, seconds in slowest_first
           for listed in [SECONDS.get(script, DEFAULT_SECONDS)]
           if script not in live and abs(seconds - listed) > max(OFF_SECONDS, listed / 2)]
    if off:
        print("off from SECONDS, by which the shards are dealt (update it): " + ", ".join(off))
    print(f"{PROG}: {'PASSED' if passed else 'FAILED'}: {sum(run.tests for run in runs)} tests in {len(times)} scripts, "
          f"{sum(run.pending for run in runs)} pending, {time.monotonic() - started:.0f} s")
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Gate 2 (CLAUDE.md, "Gates"): runs the GUT test scripts under tests/, in a
few Godot processes (shards) at the same time (#181).

    tools/run_tests.py               # run the game tests
    tools/run_tests.py --assets      # and the asset tests
    tools/run_tests.py --shards 1    # in one process, one script after another
    tools/run_tests.py --list        # print which shard runs which script
    tools/run_tests.py --asset-paths # print the paths that make a change an asset change

- **Two sets** (#237). The game tests are every tests/test_*.gd: they run
  every time, as one unsharded GUT run does (-gdir=res://tests). The asset
  tests, every tests/assets/test_*.gd, test the asset tools (tools/blender/,
  tools/asset_pipeline/, tools/worldgen/, tools/trials/, the tools/*.gd generators and renderers, the triage
  app) and measure the assets they made. Once approved, an asset no longer
  changes, so they run only when asked for (--assets, or by hand in CI) or
  when a change touches one of ASSET_PATHS (CI runs them then on its own). A
  test script anywhere else under tests/ is in neither set: the run refuses
  to start.

It runs each script of its set(s) in one shard. It exits 0 only when every
process exits 0 and reports every script it was given, with no failing test
and at least one test in each script. So a missing import cache, a script
that doesn't parse (GUT skips both, and exits 0) and a shard that crashes or
runs nothing all fail the gate.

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
  them until the next run.
- **Shards**: by default, for the game tests one per GAME_CORES_PER_SHARD
  cores, at most GAME_MAX_SHARDS, and with --assets one per
  ASSET_CORES_PER_SHARD cores, at most ASSET_MAX_SHARDS, so that two lanes
  can run this at once (#239). The scripts are dealt out by SECONDS, the
  longest first, the same way every time, and each shard runs its own
  longest first. A run takes at least as long as its longest script, so split
  one that outgrows a shard's share.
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
# shard that cleans models up in Blender (--assets) keeps about 4 busy.
GAME_CORES_PER_SHARD = 2
GAME_MAX_SHARDS = 12
ASSET_CORES_PER_SHARD = 6
ASSET_MAX_SHARDS = 4

TESTS_DIR = "tests"
ASSETS_DIR = "tests/assets"
# The asset tools and the assets they made, and the asset tests and what
# only they use (#237): git pathspecs, from the repo root. A change to one of
# them runs the asset tests in CI (.github/workflows/ci.yml asks for them with
# --asset-paths). tests/test_run_tests_py.gd checks that each still names a
# file, and that they hold every tool and asset of tools/asset_manifest.json
# and every tool and debug scene an asset test names.
ASSET_PATHS = [
    ASSETS_DIR,
    "tests/fixtures/asset_batches",
    "tests/fixtures/asset_logs",
    "tools/blender",
    "tools/asset_pipeline",
    # The world map's tool, its layout and its test spec (#245).
    "tools/worldgen",
    "data/world",
    "tests/fixtures/worldgen",
    # The Terrain3D trial, which stands on that map (#247).
    "tools/trials",
    "tools/asset_manifest.gd",
    "tools/asset_manifest.json",
    "tools/asset_reviews.json",
    "tools/build_base_body_idle.gd",
    "tools/generate_*.gd",
    "tools/render_*.gd",
    "assets",
    "asset_batches",
    "data/trees",
    "addons/cosmo_tree_gen",
    "scenes/debug/asset_*",
    "scripts/debug/asset_*",
    "scenes/debug/gear_fitting.tscn",
    "scripts/debug/gear_fitting.gd",
    "triage",
    # What decides which tests run, so that a change to it runs both sets.
    "tools/run_tests.py",
    ".github/workflows/ci.yml",
]

# About how long the scripts of 3 s or more take in a sharded run, whole
# (before_all() and after_all() included), to share them out evenly; every
# other script counts as DEFAULT_SECONDS. Only the balance depends on these.
# Each run prints its slowest scripts, and the ones far off from these:
# update them from that. #237 measured the game tests' in a run of their own,
# and the asset tests' in a run with --assets.
DEFAULT_SECONDS = 1
SECONDS = {
    # The game tests.
    "tests/test_base_body.gd": 7,
    "tests/test_base_body_village.gd": 7,
    "tests/test_character_creator.gd": 17,
    "tests/test_character_creator_village.gd": 8,
    "tests/test_character_gear.gd": 7,
    "tests/test_check_scripts_py.gd": 22,
    "tests/test_conversation.gd": 16,
    "tests/test_conversation_dialogue.gd": 8,
    "tests/test_crafting_village.gd": 4,
    "tests/test_hearing_village.gd": 27,
    "tests/test_inventory_recipe_book_village.gd": 5,
    "tests/test_items_village.gd": 14,
    "tests/test_journal_village.gd": 3,
    "tests/test_law_village.gd": 5,
    "tests/test_npc_bodies_village.gd": 4,
    "tests/test_penance_village.gd": 4,
    "tests/test_player_controller.gd": 20,
    "tests/test_quests_village.gd": 11,
    "tests/test_run_tests_py.gd": 9,
    "tests/test_save_game.gd": 10,
    "tests/test_theft_village.gd": 6,
    "tests/test_village.gd": 5,
    "tests/test_village_npc_day.gd": 24,
    "tests/test_village_npcs.gd": 21,
    "tests/test_village_walk.gd": 23,
    "tests/test_village_walk_from_workshop.gd": 20,
    "tests/test_workbench_village.gd": 4,
    "tests/test_world_events_village.gd": 3,
    # The asset tests (--assets).
    "tests/assets/test_asset_pipeline.gd": 5,
    "tests/assets/test_asset_queue.gd": 5,
    "tests/assets/test_asset_queue_estimate.gd": 4,
    "tests/assets/test_asset_showcase.gd": 5,
    "tests/assets/test_asset_triage.gd": 45,
    "tests/assets/test_beards.gd": 57,
    "tests/assets/test_braided_hair.gd": 17,
    "tests/assets/test_build_hair.gd": 240,
    "tests/assets/test_cleanup_garments.gd": 120,
    "tests/assets/test_cleanup_generated.gd": 3,
    "tests/assets/test_cleanup_props.gd": 156,
    "tests/assets/test_cleanup_shadows.gd": 93,
    "tests/assets/test_cleanup_shapes.gd": 181,
    "tests/assets/test_gear_fitting_debug.gd": 5,
    "tests/assets/test_hair_showcase.gd": 6,
    "tests/assets/test_long_hair.gd": 20,
    "tests/assets/test_short_hair.gd": 21,
    "tests/assets/test_tied_hair.gd": 20,
    "tests/assets/test_vast_session.gd": 15,
    "tests/assets/test_worldgen.gd": 9,
    "tests/assets/test_worldgen_detail.gd": 8,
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
    """(game, asset, neither): every test_*.gd under tests/, as paths from the
    repo root, sorted. The game tests are tests/test_*.gd, which GUT's
    -gdir=res://tests finds; the asset tests tests/assets/test_*.gd, which
    -gdir=res://tests/assets finds; any other is in neither set."""
    sets = {TESTS_DIR: [], ASSETS_DIR: []}
    neither = []
    for folder, folders, names in os.walk(os.path.join(REPO, TESTS_DIR)):
        folders[:] = [name for name in folders if not name.startswith(".")]
        for name in names:
            if name.startswith("test_") and name.endswith(".gd"):
                path = os.path.relpath(os.path.join(folder, name), REPO)
                sets.get(os.path.dirname(path), neither).append(path)
    return sorted(sets[TESTS_DIR]), sorted(sets[ASSETS_DIR]), sorted(neither)


def is_llm_test(script):
    with open(os.path.join(REPO, script), encoding="utf-8") as f:
        return LLM_TEST.search(f.read()) is not None


def llm_tests_run():
    """Whether LlmTest scripts run rather than skip themselves (LlmTest.skip_reason())."""
    return os.environ.get(SKIP_LLM, "") in ("", "0") and shutil.which("claude") is not None


def default_shards(assets=False):
    """How many shards a run of the game tests has by default here, or with
    [assets] one of both sets: by the cores this process may use."""
    per, most = (ASSET_CORES_PER_SHARD, ASSET_MAX_SHARDS) if assets else (GAME_CORES_PER_SHARD, GAME_MAX_SHARDS)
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


def plan(count, assets=False):
    """({shard: its scripts}, the scripts of the live process, which runs after
    them): the game tests, and with [assets] the asset tests too."""
    game, asset, neither = test_scripts()
    if neither:
        fail("in neither the game tests (tests/) nor the asset tests (tests/assets/): " + ", ".join(neither))
    scripts = game + asset if assets else game
    live = [script for script in scripts if is_llm_test(script)] if llm_tests_run() else []
    shards = deal([script for script in scripts if script not in live], count)
    return {f"shard-{i}": shard for i, shard in enumerate(shards, 1)}, live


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


def wait(runs, may_skip):
    """Waits for [runs], printing each one's results as it ends; returns
    whether all passed."""
    passed, left = True, list(runs)
    while left:
        for run in [run for run in left if run.done()]:
            left.remove(run)
            problems = run.check(may_skip)
            passed = passed and not problems
            print(f"{run.name}: {'FAILED' if problems else 'passed'}: {run.tests} tests in {len(run.scripts)} scripts, "
                  f"{run.pending} pending, {run.seconds:.0f} s", flush=True)
            for problem in problems:
                print("  " + problem, flush=True)
        time.sleep(0.1)
    return passed


def main():
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--shards", type=int,
                        help="how many processes to share the scripts over (default here: "
                             f"{default_shards()}, or {default_shards(True)} with --assets)")
    parser.add_argument("--assets", action="store_true",
                        help="run the asset tests (tests/assets/) too: for a change to an asset tool or an asset")
    parser.add_argument("--list", action="store_true", help="print each shard's scripts, and run nothing")
    parser.add_argument("--asset-paths", action="store_true",
                        help="print the paths of the asset tools and assets (git pathspecs), and run nothing")
    parser.add_argument("--godot", default="godot", help="the Godot to run (default: the one on PATH)")
    args = parser.parse_args()
    if args.shards is None:
        args.shards = default_shards(args.assets)
    if args.shards < 1:
        parser.error("--shards must be at least 1")
    if args.asset_paths:
        print("\n".join(ASSET_PATHS))
        return 0
    shards, live = plan(args.shards, args.assets)
    if args.list:
        for name, scripts in list(shards.items()) + [(LIVE, live)]:
            for script in scripts:
                print(f"{name} res://{script}")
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
        if re.fullmatch(rf"(shard-\d+|{LIVE})(\.log|\.xml|\.times)?", name):
            shutil.rmtree(path) if os.path.isdir(path) else os.remove(path)

    # A live-LLM test that should run counts as a failure when it skips itself.
    may_skip = set() if live else {script for scripts in shards.values() for script in scripts if is_llm_test(script)}
    started = time.monotonic()
    print(f"{PROG}: {sum(map(len, shards.values()))} {'game and asset' if args.assets else 'game'} scripts "
          f"in {len(shards)} shard(s)"
          + (f", then {len(live)} live-LLM scripts on their own" if live else "") + f"; logs in {data}", flush=True)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    runs = []
    try:
        for name, scripts in shards.items():
            runs.append(Run(name, scripts, args.godot, data, lock))
        passed = wait(runs, may_skip)
        if live:
            runs.append(Run(LIVE, live, args.godot, data, lock, own_user_data=False))
            passed = wait(runs[-1:], may_skip) and passed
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

#!/usr/bin/env python3
"""Gate 1 (CLAUDE.md, "Gates"): imports the project, then checks that every
asset was imported (#343) and that every project script parses, several scripts
at the same time (#184).

    tools/check_scripts.py             # import, then check every script
    tools/check_scripts.py --jobs 1    # check one script after another
    tools/check_scripts.py --list      # print the scripts it checks

It exits 0 only when every asset is imported, and `godot --check-only` exits 0
for every .gd file outside addons/ and .godot/, and outside the folders with a
.gdignore, which Godot doesn't see either (such as tools/trials/terrain3d/, a
project of its own). The import runs first, on its own: the checks read the
cache it writes, and none starts when it fails. A script that fails stops no
other check, so one run shows every error.

- **Assets**: Godot exits 0 when it can't import an asset. It writes
  `valid=false` in the asset's .import file then, so that is what fails the gate,
  like an .import file whose asset is gone, or whose imported files are missing.
- **Output**: what Godot prints about a script is kept, and printed in one
  block under the script's name, so that the errors of checks that run at the
  same time never mix. The scripts that failed come last, and the last line
  names them all. Before them come the scripts that passed with something to
  say: Godot exits 0 for many a script that only depends on a broken one.
- **user://**: a check writes nothing but its log, user://logs/godot.log, and
  renames or deletes the older logs there. So that checks don't do that to
  each other's logs (or to the game's), each has an XDG_DATA_HOME of its own,
  in a temporary directory. The import keeps the caller's.
- **No display**: Godot gets none, because it reports a project it cannot load
  in a dialog box, even with --headless, and waits until someone closes it.
- **Jobs**: by default one check per core, at most MAX_JOBS. A check keeps one
  core busy for 0.2 to 0.7 s and takes up to 250 MB of memory.

Exit codes: 0 every script passed, 1 the import or a script failed, 2 the run
could not start (bad usage, no Godot, no scripts).
"""

import argparse
import concurrent.futures
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

PROG = "check_scripts.py"
REPO = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))

# A third of the owner's 24 cores, so that two lanes can run the gates at
# once. A CI runner has fewer cores, and nothing else to do: it uses them all.
MAX_JOBS = 8

# Directories in the repo root that hold no project scripts.
SKIPPED = ("addons", ".godot")
BANNER = "Godot Engine v"


def fail(message):
    print(f"{PROG}: {message}", file=sys.stderr)
    sys.exit(2)


def raise_error(error):
    raise error


def project_scripts():
    """Every .gd file outside SKIPPED and any folder with a .gdignore: paths
    from the repo root, sorted."""
    found = []
    for folder, folders, names in os.walk(REPO, onerror=raise_error):
        if folder == REPO:
            folders[:] = [name for name in folders if name not in SKIPPED]
        if ".gdignore" in names:
            folders.clear()
            continue
        found += [os.path.relpath(os.path.join(folder, name), REPO) for name in names if name.endswith(".gd")]
    return sorted(found)


def asset_settings():
    """The .import file of every asset that Godot sees: paths from the repo root,
    sorted. It doesn't look in hidden folders, in those with a .gdignore, or in
    another project."""
    found = []
    for folder, folders, names in os.walk(REPO, onerror=raise_error):
        if ".gdignore" in names or (folder != REPO and "project.godot" in names):
            folders.clear()
            continue
        folders[:] = [name for name in folders if not name.startswith(".")]
        found += [os.path.relpath(os.path.join(folder, name), REPO) for name in names if name.endswith(".import")]
    return sorted(found)


def not_imported(settings):
    """Why the asset of the .import file [settings] is not imported, or None."""
    with open(os.path.join(REPO, settings), encoding="utf-8", errors="replace") as f:
        text = f.read()
    if re.search(r'^importer="(keep|skip)"', text, re.MULTILINE):
        return None
    if not os.path.exists(os.path.join(REPO, settings.removesuffix(".import"))):
        return f"the asset is gone, but {settings} is still there"
    if re.search(r"^valid=false", text, re.MULTILINE):
        return (f"Godot can't import it; its errors are above when this run tried. It wrote valid=false in {settings}, "
                "and doesn't try again before that line is gone (`git restore` that file)")
    made = re.search(r"^dest_files=(.*)$", text, re.MULTILINE)
    missing = [path for path in re.findall(r'"res://([^"]*)"', made.group(1) if made else "")
               if not os.path.exists(os.path.join(REPO, path))]
    return f"the import didn't make {', '.join(missing)}" if missing else None


def default_jobs():
    return min(MAX_JOBS, len(os.sched_getaffinity(0)))


def environment(**changes):
    """The caller's environment without its display, with [changes]."""
    env = {name: value for name, value in os.environ.items() if name not in ("DISPLAY", "WAYLAND_DISPLAY")}
    return dict(env, **changes)


def check(godot, script, data):
    """Checks [script] with [data] as its XDG_DATA_HOME; returns Godot's exit
    code and what it printed besides its banner."""
    os.makedirs(data)
    done = subprocess.run([godot, "--headless", "--check-only", "-s", script], cwd=REPO,
                          env=environment(XDG_DATA_HOME=data), stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    lines = done.stdout.decode(errors="replace").splitlines()
    return done.returncode, [line for line in lines if line.strip() and not line.startswith(BANNER)]


def check_all(godot, scripts, jobs):
    """Checks [scripts], [jobs] at a time, and prints what Godot said about
    them, the failures last; returns the scripts that failed, sorted."""
    failed = {}
    with tempfile.TemporaryDirectory(prefix="rpg-gate1-") as data:
        pool = concurrent.futures.ThreadPoolExecutor(jobs)
        try:
            checks = {pool.submit(check, godot, script, os.path.join(data, str(i))): script
                      for i, script in enumerate(scripts)}
            for done in concurrent.futures.as_completed(checks):
                script, (code, lines) = checks[done], done.result()
                if code != 0:
                    failed[script] = [f"{script}: FAILED (Godot exited with {code}):"] + lines
                elif lines:
                    print("\n  ".join([f"{script}: passed, but Godot printed:"] + lines), flush=True)
        finally:
            pool.shutdown(cancel_futures=True)
    for script in sorted(failed):
        print("\n  ".join(failed[script]), flush=True)
    return sorted(failed)


def main():
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("--jobs", type=int, default=default_jobs(),
                        help="how many scripts to check at the same time (default here: %(default)s)")
    parser.add_argument("--list", action="store_true", help="print the scripts, and run nothing")
    parser.add_argument("--godot", default="godot", help="the Godot to run (default: the one on PATH)")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    if args.list:
        print("\n".join(project_scripts()))
        return 0
    if shutil.which(args.godot) is None:
        fail(f"`{args.godot}` is not on PATH")

    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    started = time.monotonic()
    code = subprocess.run([args.godot, "--headless", "--import"], cwd=REPO, env=environment(),
                          stdin=subprocess.DEVNULL).returncode
    if code != 0:
        print(f"{PROG}: FAILED: the import failed (Godot exited with {code}); no script was checked", flush=True)
        return 1
    reasons = {settings.removesuffix(".import"): not_imported(settings) for settings in asset_settings()}
    failed = [asset for asset, reason in reasons.items() if reason]
    if failed:
        for asset in failed:
            print(f"{asset}: FAILED: {reasons[asset]}")
        print(f"{PROG}: FAILED: {len(failed)} of {len(reasons)} assets are not imported; no script was checked: "
              f"{', '.join(failed)}", flush=True)
        return 1
    imported = time.monotonic()
    scripts = project_scripts()
    if not scripts:
        fail("found no scripts to check")
    failed = check_all(args.godot, scripts, args.jobs)
    times = f"import {imported - started:.0f} s, checks {time.monotonic() - imported:.0f} s, {args.jobs} at a time"
    if failed:
        print(f"{PROG}: FAILED: {len(failed)} of {len(scripts)} scripts failed ({times}): {', '.join(failed)}")
        return 1
    print(f"{PROG}: PASSED: {len(scripts)} scripts ({times})")
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Says what on the plots has another look than it had in an earlier commit (#581; docs/design/plots.md, "Each thing keeps its look"): another shape, size, colour or material, what is new there and what is gone.

    tools/plots/compare_plots.py                  # against where this branch left main
    tools/plots/compare_plots.py --base HEAD      # against the last commit
    tools/plots/compare_plots.py --only brindle

It builds the plots of that commit in a copy of the repo of its own, in ~/.cache, and compares them with those of the files as they are here. Ends with 1 when something has another look. Import first when a model or a texture is new here."""

import argparse
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LOOKS = os.path.join("tools", "plots", "plot_looks.gd")
PROG = "compare_plots.py"


class Failed(Exception):
    pass


def run(command, where, **more):
    done = subprocess.run(command, cwd=where, stdout=subprocess.PIPE, stderr=subprocess.PIPE, **more)
    if done.returncode != 0:
        raise Failed(f"{' '.join(command)} failed:\n{done.stderr.decode(errors='replace')[-3000:]}")
    return done.stdout


def format_of(root):
    """How the looks are written down there, or None where nobody can."""
    try:
        with open(os.path.join(root, LOOKS), encoding="utf-8") as f:
            found = re.search(r"^const FORMAT := (\d+)$", f.read(), re.M)
    except FileNotFoundError:
        return None
    return found.group(1) if found else None


def lay_out(base, root):
    """Puts the repo in [root] as it was in the commit [base], with what is imported here: what differs is imported again there."""
    packed = os.path.join(root, "base.tar")
    with open(packed, "wb") as f:
        if subprocess.run(["git", "archive", base], cwd=REPO, stdout=f).returncode != 0:
            raise Failed(f"git archive {base} failed")
    run(["tar", "-xf", packed, "-C", root], REPO)
    os.remove(packed)
    if os.path.isdir(os.path.join(REPO, ".godot")):
        # A copy, never a link: Godot writes in it.
        run(["cp", "-a", "--reflink=auto", os.path.join(REPO, ".godot"), os.path.join(root, ".godot")], REPO)
    if format_of(root) != format_of(REPO):
        shutil.copy(os.path.join(REPO, LOOKS), os.path.join(root, LOOKS))


def commons(root, out):
    """Writes the common land of the towns of [root] in [out], as plots. In a process of its own, because the two commits have a town_plan.py each."""
    sys.path.insert(0, os.path.join(root, "tools", "worldgen"))
    import town_plan
    import towns

    found = {}
    for path in sorted(glob.glob(os.path.join(root, "data", "towns", "*.json"))):
        plan = towns.plan_of(os.path.splitext(os.path.basename(path))[0])
        if plan is not None:
            for _, middle, plot in plan.commons():
                # By its square, as they are named since #607: before that they were counted.
                found["_".join([plan.id, "common", *(str(int(at // town_plan.SQUARE)) for at in middle)])] = {**plot, "house": "none"}
            planks = plan.planks()
            if planks is not None:
                found[planks[0]] = {**planks[2], "house": "none", "water": -town_plan.DECK}
    with open(out, "w", encoding="utf-8") as f:
        json.dump(found, f, default=lambda one: one.tolist())


def looks(root, godot, only, folder, what):
    """Has Godot write down the looks in [root], or compare them: [what] is the option and the file for that."""
    also = os.path.join(folder, f"commons_{what[0].strip('-')}.json")
    run([sys.executable, "-B", os.path.abspath(__file__), "--commons", root, also], root)
    command = [godot, "--headless", "-s", LOOKS, "--", *what, "--also", also]
    for id in only:
        command += ["--only", id]
    done = subprocess.run(command, cwd=root, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, errors="replace")
    if done.returncode not in (0, 1) or "SCRIPT ERROR" in done.stderr or what[0] == "--write" and not os.path.exists(what[1]):
        raise Failed(f"{LOOKS} failed in {root}:\n{done.stderr[-3000:]}")
    return done


def main():
    parser = argparse.ArgumentParser(prog=PROG, description="Says what on the plots looks otherwise than in an earlier commit.")
    parser.add_argument("--base", help="the commit to compare with (default: where this branch left main)")
    parser.add_argument("--only", action="append", default=[], metavar="ID", help="only this plot, or piece of common land; more than once for more")
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--commons", nargs=2, help=argparse.SUPPRESS)
    args = parser.parse_args()
    if args.commons:
        return commons(*args.commons)
    sys.path.insert(0, os.path.join(REPO, "tools", "worldgen"))
    import ground_env

    ground_env.enter(PROG)
    cache = os.path.join(os.path.expanduser("~"), ".cache", "rpg-plots")
    os.makedirs(cache, exist_ok=True)
    try:
        base = run(["git", "rev-parse", "--verify", "--quiet", f"{args.base}^{{commit}}"] if args.base else ["git", "merge-base", "HEAD", "main"], REPO).decode().strip()
        with tempfile.TemporaryDirectory(dir=cache) as folder:
            root = os.path.join(folder, "base")
            os.mkdir(root)
            lay_out(base, root)
            run([args.godot, "--headless", "--import"], root)
            before = os.path.join(folder, "before.json")
            looks(root, args.godot, args.only, folder, ["--write", before])
            done = looks(REPO, args.godot, args.only, folder, ["--against", before])
    except Failed as error:
        print(f"{PROG}: {error}", file=sys.stderr)
        return 2
    print(f"against {base[:10]}:")
    print("\n".join(line for line in done.stdout.splitlines() if line.strip() and not line.startswith("Godot Engine")))
    return done.returncode


if __name__ == "__main__":
    sys.exit(main())

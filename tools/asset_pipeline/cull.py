#!/usr/bin/env python3
"""Applies Claude's cull log to a batch's images (docs/ASSET_PIPELINE.md,
"Culling criteria"; #136).

    python3 tools/asset_pipeline/cull.py asset_batches/hair_01.json [--out DIR] [--dry-run]

Claude reads every image the batch made and writes <out>/<batch>/cull.json:

    {
        "batch": "hair_01",
        "images": {
            "crop_side_part_1": {"verdict": "kept", "reason": "best of four: whole, centred, clean"},
            "crop_side_part_2": {"verdict": "dropped", "reason": "perspective: shot from close, the bust leans"}
        }
    }

Every image of the batch that is in <out>/<batch>/ (or already in culled/)
needs an entry, and every entry a verdict (kept or dropped) and a reason
that names the criterion it follows. cull.py moves each dropped PNG into
<out>/<batch>/culled/, so the owner's audit can still see it, and moves a
kept one back from there (when the audit changed a verdict). Step 8's rsync
then deletes the dropped ones on the instance, as before.

It refuses (exit 2, nothing moved) a log that misses an image, names an
image the batch did not make, or has an entry without a verdict or a
reason. It warns when an asset has no image kept. --dry-run prints what it
would move. Standard library only.
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import batch as batches  # noqa: E402

PROG = "cull.py"
VERDICTS = ("kept", "dropped")


def where(run_dir, stem):
    """Where an image's PNG is: "here" (the batch's directory), "culled",
    or None."""
    name = stem + ".png"
    if os.path.exists(os.path.join(run_dir, name)):
        return "here"
    if os.path.exists(os.path.join(run_dir, batches.CULLED, name)):
        return "culled"
    return None


def read_log(run_dir):
    """The cull log's images, or raises BatchError."""
    path = os.path.join(run_dir, batches.CULL_LOG)
    data = batches.read_json(path)
    if not isinstance(data, dict) or not isinstance(data.get("images"), dict):
        raise batches.BatchError(path, ["it must be an object with an \"images\" object"])
    return path, data


def check(batch, run_dir):
    """(log, problems): the cull log and every reason to refuse it."""
    path, data = read_log(run_dir)
    log = data["images"]
    problems = []
    if data.get("batch") != batch.name:
        problems.append(f"\"batch\" is {json.dumps(data.get('batch'))}; it must be \"{batch.name}\"")
    stems = {image["stem"] for image in batch.images()}
    for stem, entry in log.items():
        if stem not in stems:
            problems.append(f"{stem}: not an image of the batch")
            continue
        if not isinstance(entry, dict):
            problems.append(f"{stem}: the entry must be an object with a verdict and a reason")
            continue
        if entry.get("verdict") not in VERDICTS:
            problems.append(f"{stem}: \"verdict\" is {json.dumps(entry.get('verdict'))}; it must be "
                            f"{' or '.join(VERDICTS)}")
        reason = entry.get("reason")
        if not isinstance(reason, str) or not reason.strip():
            problems.append(f"{stem}: no reason; name the criterion the verdict follows")
        if where(run_dir, stem) is None:
            problems.append(f"{stem}: in the log, but its PNG is neither in {run_dir}/ nor in "
                            f"{batches.CULLED}/")
    for image in batch.images():
        if image["stem"] not in log and where(run_dir, image["stem"]) is not None:
            problems.append(f"{image['stem']}: made, but not in the log")
    return path, log, problems


def plan(batch, run_dir, log):
    """(moves, empty): the files to move, as (what, stem, from, to), and the ids
    of the assets with no image kept."""
    moves = []
    kept = {}
    for image in batch.images():
        stem = image["stem"]
        asset = image["asset"]["id"]
        kept.setdefault(asset, 0)
        entry = log.get(stem)
        if entry is None:
            continue
        name = stem + ".png"
        here = os.path.join(run_dir, name)
        culled = os.path.join(run_dir, batches.CULLED, name)
        place = where(run_dir, stem)
        if entry["verdict"] == "kept":
            kept[asset] += 1
            if place == "culled":
                moves.append(("keep again", stem, culled, here))
        elif place == "here":
            moves.append(("drop", stem, here, culled))
    return moves, [asset for asset, n in kept.items() if n == 0]


def main():
    args = batches.parser(__doc__.splitlines()[0]).parse_args()
    batch = batches.load_or_exit(PROG, args.batch)
    run_dir = batch.run_dir(args.out)
    print(f"{PROG}: {batches.summary(batch)}")
    try:
        path, log, problems = check(batch, run_dir)
    except batches.BatchError as e:
        print("\n".join(f"{PROG}: {e.path}: {error}" for error in e.errors), file=sys.stderr)
        print(f"{PROG}: nothing was moved", file=sys.stderr)
        return 2
    if problems:
        print("\n".join(f"{PROG}: {path}: {problem}" for problem in problems), file=sys.stderr)
        print(f"{PROG}: the cull log is not complete; nothing was moved", file=sys.stderr)
        return 2
    moves, empty = plan(batch, run_dir, log)
    kept = sum(1 for entry in log.values() if entry["verdict"] == "kept")
    print(f"{PROG}: {kept} kept, {len(log) - kept} dropped, of {len(log)} in the log")
    for asset in empty:
        print(f"{PROG}: warning: {asset}: no image kept", file=sys.stderr)
    for verb, stem, src, dst in moves:
        print(f"  {verb} {stem}.png: {os.path.relpath(src, run_dir)} -> {os.path.relpath(dst, run_dir)}")
    if args.dry_run:
        print(f"{PROG}: dry run; would move {len(moves)} images")
        return 0
    if moves:
        os.makedirs(os.path.join(run_dir, batches.CULLED), exist_ok=True)
    for _, _, src, dst in moves:
        os.replace(src, dst)
    print(f"{PROG}: moved {len(moves)} images")
    return 0


if __name__ == "__main__":
    sys.exit(main())

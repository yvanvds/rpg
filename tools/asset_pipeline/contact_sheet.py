#!/usr/bin/env python3
"""The contact sheet for auditing a batch's culling (docs/ASSET_PIPELINE.md).

    python3 tools/asset_pipeline/contact_sheet.py asset_batches/hair_01.json [--out DIR] [--dry-run]

Writes <out>/<batch>/contact_sheet.html: one row per asset with its prompt
and every variant generate_images.py made, each captioned with its file
name. When the batch has Claude's cull log (<out>/<batch>/cull.json, which
cull.py applies), each image shows its verdict, kept or dropped, and the
reason; a dropped image is shown dimmed, from culled/. Without a log, an
image whose file is gone shows as culled. The owner audits the culling
here, after the session.

--dry-run validates the batch and prints what the sheet would show. Standard
library only: no GPU, no image library.
"""

import html
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import batch as batches  # noqa: E402

PROG = "contact_sheet.py"
SHEET = "contact_sheet.html"

STYLE = """
body { font-family: sans-serif; background: #2b2b2b; color: #ddd; margin: 1.5em; }
h1 { font-size: 1.4em; } h2 { font-size: 1.05em; margin: 1.5em 0 0.2em; }
.prompt { font-size: 0.8em; color: #aaa; max-width: 70em; }
.row { display: flex; flex-wrap: wrap; gap: 0.8em; }
figure { margin: 0; } figure img { width: 256px; height: 256px; object-fit: contain; background: #fff; }
figcaption { font-size: 0.8em; font-family: monospace; }
.dropped img { opacity: 0.35; }
.reason { font-size: 0.8em; max-width: 256px; color: #ccc; }
.verdict-kept { color: #8c8; } .verdict-dropped { color: #d88; }
.culled { width: 256px; height: 256px; display: flex; align-items: center; justify-content: center;
          border: 1px dashed #666; color: #777; }
"""


def read_cull_log(run_dir):
    """The cull log's images ({stem: {verdict, reason}}), or None when the
    batch has none (or it is not readable)."""
    path = os.path.join(run_dir, batches.CULL_LOG)
    if not os.path.exists(path):
        return None
    try:
        with open(path, encoding="utf-8") as f:
            images = json.load(f).get("images")
    except (OSError, ValueError, AttributeError) as e:
        print(f"{PROG}: {path}: not read ({e}); the sheet shows no verdicts", file=sys.stderr)
        return None
    return images if isinstance(images, dict) else None


def statuses(batch, run_dir, log=None):
    """(image, status, file, entry) for every image. status is kept (its
    file is in the batch's directory), dropped (in culled/), culled (made,
    then deleted) or not made; file is the PNG's path relative to run_dir,
    or None; entry is its cull log entry, or None."""
    made = batches.read_manifest(run_dir)["images"]
    log = log or {}
    out = []
    for image in batch.images():
        name = image["stem"] + ".png"
        entry = log.get(image["stem"])
        entry = entry if isinstance(entry, dict) else None
        if os.path.exists(os.path.join(run_dir, name)):
            out.append((image, "kept", name, entry))
        elif os.path.exists(os.path.join(run_dir, batches.CULLED, name)):
            out.append((image, "dropped", f"{batches.CULLED}/{name}", entry))
        else:
            out.append((image, "culled" if image["stem"] in made else "not made", None, entry))
    return out


def verdict(status, entry):
    """What the sheet says about an image: the log's verdict and reason,
    and whether the files agree with it."""
    if entry is None:
        return status, ""
    said = str(entry.get("verdict", "?"))
    reason = str(entry.get("reason", ""))
    if status in ("kept", "dropped") and said != status:
        said = f"{said} (not applied: run cull.py)"
    return said, reason


def render(batch, rows, has_log=False):
    kept = sum(1 for row in rows if row[1] == "kept")
    gone = sum(1 for row in rows if row[1] in ("dropped", "culled"))
    if has_log:
        intro = (f"{kept} kept, {gone} dropped, of {len(rows)}, by Claude's cull log (cull.json). "
                 "Check each verdict and its reason; a dropped image is dimmed.")
    else:
        intro = f"{kept} kept, {gone} culled, of {len(rows)}. There is no cull log (cull.json) yet."
    parts = [f"<!DOCTYPE html>\n<html><head><meta charset=\"utf-8\"><title>{html.escape(batch.name)}</title>",
             f"<style>{STYLE}</style></head><body>",
             f"<h1>Batch {html.escape(batch.name)}</h1>",
             f"<p>{html.escape(intro)}</p>"]
    last = None
    for image, status, path, entry in rows:
        asset = image["asset"]
        if asset["id"] != last:
            if last is not None:
                parts.append("</div>")
            last = asset["id"]
            parts.append(f"<h2>{html.escape(asset['id'])} <small>({html.escape(asset['kind'])})</small></h2>")
            parts.append(f"<p class=\"prompt\">{html.escape(asset['prompt'])}</p><div class=\"row\">")
        name = image["stem"] + ".png"
        said, reason = verdict(status, entry)
        caption = html.escape(name)
        if entry is not None:
            kind = str(entry.get("verdict", ""))
            caption += (f"<br><span class=\"verdict-{html.escape(kind)}\">{html.escape(said)}</span>"
                        f"<div class=\"reason\">{html.escape(reason)}</div>")
        if path is not None:
            css = " class=\"dropped\"" if status == "dropped" else ""
            parts.append(f"<figure{css}><a href=\"{html.escape(path)}\"><img src=\"{html.escape(path)}\" "
                         f"loading=\"lazy\"></a><figcaption>{caption}</figcaption></figure>")
        else:
            parts.append(f"<figure><div class=\"culled\">{status}</div>"
                         f"<figcaption>{caption}</figcaption></figure>")
    parts.append("</div></body></html>\n")
    return "\n".join(parts)


def main():
    args = batches.parser(__doc__.splitlines()[0]).parse_args()
    batch = batches.load_or_exit(PROG, args.batch)
    run_dir = batch.run_dir(args.out)
    log = read_cull_log(run_dir)
    rows = statuses(batch, run_dir, log)
    counts = {status: sum(1 for row in rows if row[1] == status)
              for status in ("kept", "dropped", "culled", "not made")}
    print(f"{PROG}: {batches.summary(batch)}")
    print(f"{PROG}: in {run_dir}/: {counts['kept']} kept, {counts['dropped']} dropped (in "
          f"{batches.CULLED}/), {counts['culled']} culled, {counts['not made']} not made yet; "
          f"{'with' if log is not None else 'no'} cull log")
    path = os.path.join(run_dir, SHEET)
    if args.dry_run:
        for image, status, _, entry in rows:
            said, reason = verdict(status, entry)
            print(f"  {image['stem']}.png  {said}" + (f": {reason}" if reason else ""))
        print(f"{PROG}: dry run; would write {path}")
        return 0
    if not os.path.isdir(run_dir):
        print(f"{PROG}: {run_dir} does not exist; run generate_images.py first", file=sys.stderr)
        return 1
    with open(path, "w", encoding="utf-8") as f:
        f.write(render(batch, rows, log is not None))
    print(f"{PROG}: wrote {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""The contact sheet for culling a batch (docs/ASSET_PIPELINE.md).

    python3 tools/asset_pipeline/contact_sheet.py asset_batches/hair_01.json [--out DIR] [--dry-run]

Writes <out>/<batch>/contact_sheet.html: one row per asset with its prompt
and every variant generate_images.py made, each captioned with its file
name. Open it in a browser, then delete the PNG of every image that is not
good enough; deleting is the culling. Run it again to see what is left: an
image whose file is gone shows as culled.

--dry-run validates the batch and prints what the sheet would show. Standard
library only: no GPU, no image library.
"""

import html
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
.culled { width: 256px; height: 256px; display: flex; align-items: center; justify-content: center;
          border: 1px dashed #666; color: #777; }
"""


def statuses(batch, run_dir):
    """(image, status) for every image: kept (its file is there), culled
    (made, then deleted) or not made."""
    made = batches.read_manifest(run_dir)["images"]
    out = []
    for image in batch.images():
        if os.path.exists(os.path.join(run_dir, image["stem"] + ".png")):
            out.append((image, "kept"))
        else:
            out.append((image, "culled" if image["stem"] in made else "not made"))
    return out


def render(batch, rows):
    kept = sum(1 for _, status in rows if status == "kept")
    culled = sum(1 for _, status in rows if status == "culled")
    parts = [f"<!DOCTYPE html>\n<html><head><meta charset=\"utf-8\"><title>{html.escape(batch.name)}</title>",
             f"<style>{STYLE}</style></head><body>",
             f"<h1>Batch {html.escape(batch.name)}</h1>",
             f"<p>{kept} kept, {culled} culled, of {len(rows)}. Delete the PNG of every image that is not "
             "good enough, then run contact_sheet.py again.</p>"]
    last = None
    for image, status in rows:
        asset = image["asset"]
        if asset["id"] != last:
            if last is not None:
                parts.append("</div>")
            last = asset["id"]
            parts.append(f"<h2>{html.escape(asset['id'])} <small>({html.escape(asset['kind'])})</small></h2>")
            parts.append(f"<p class=\"prompt\">{html.escape(asset['prompt'])}</p><div class=\"row\">")
        name = image["stem"] + ".png"
        if status == "kept":
            parts.append(f"<figure><a href=\"{html.escape(name)}\"><img src=\"{html.escape(name)}\" "
                         f"loading=\"lazy\"></a><figcaption>{html.escape(name)}</figcaption></figure>")
        else:
            parts.append(f"<figure><div class=\"culled\">{status}</div>"
                         f"<figcaption>{html.escape(name)}</figcaption></figure>")
    parts.append("</div></body></html>\n")
    return "\n".join(parts)


def main():
    args = batches.parser(__doc__.splitlines()[0]).parse_args()
    batch = batches.load_or_exit(PROG, args.batch)
    run_dir = batch.run_dir(args.out)
    rows = statuses(batch, run_dir)
    counts = {status: sum(1 for _, s in rows if s == status) for status in ("kept", "culled", "not made")}
    print(f"{PROG}: {batches.summary(batch)}")
    print(f"{PROG}: in {run_dir}/: {counts['kept']} kept, {counts['culled']} culled, "
          f"{counts['not made']} not made yet")
    path = os.path.join(run_dir, SHEET)
    if args.dry_run:
        for image, status in rows:
            print(f"  {image['stem']}.png  {status}")
        print(f"{PROG}: dry run; would write {path}")
        return 0
    if not os.path.isdir(run_dir):
        print(f"{PROG}: {run_dir} does not exist; run generate_images.py first", file=sys.stderr)
        return 1
    with open(path, "w", encoding="utf-8") as f:
        f.write(render(batch, rows))
    print(f"{PROG}: wrote {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

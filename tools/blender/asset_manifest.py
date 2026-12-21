"""The asset manifest, tools/asset_manifest.json (docs/DESIGN.md, "Asset
lifecycle"), and the rules every asset tool shares, for the Blender
scripts: which assets a run builds, and that an approved asset is not
overwritten without --force. It is tools/asset_manifest.gd in Python (the
GDScript one is the one the unit tests cover); keep the two alike.

A tool owns assets, each with an id and the files it writes (as res://
paths). A run's arguments name what it builds:

- --only ID (repeatable): build these assets.
- --all: build every asset the tool owns.
- neither: build only the assets with a file that is missing, not in the
  manifest, or draft, and say which.
- --force: allow overwriting an approved file. Without it, a run that would
  overwrite one writes nothing, names the asset and fails.

After a run, record() lists each file it wrote that the manifest doesn't
know yet, as draft, with any details the tool gives (cleanup_generated.py's
provenance: the batch, id, variant and image_sha256 it was made from). A
build tool never changes a status: approving is an edit to the manifest,
or, for an AI pipeline asset, the owner's keep, which
tools/asset_pipeline/asset_queue.py apply-reviews carries out.

No bpy here, so it also runs outside Blender.
"""

import json
import os
import sys

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
PATH = os.path.join(REPO, "tools", "asset_manifest.json")
DRAFT = "draft"
APPROVED = "approved"
# The order of an entry's keys when the manifest is written; any other key
# follows, sorted.
ENTRY_KEYS = ("tool", "status", "note")


def res_path(path):
    """[path] (absolute, inside the repo) as a res:// path."""
    return "res://" + os.path.relpath(os.path.abspath(path), REPO).replace(os.sep, "/")


def abs_path(res):
    return os.path.join(REPO, res[len("res://"):])


def tool_path(script):
    """The res:// path of the tool script [script] (its __file__)."""
    return res_path(script)


def add_arguments(parser):
    """Adds --only, --all and --force to an argparse [parser]."""
    parser.add_argument("--only", metavar="ID", action="append", default=[],
                        help="build this asset (repeatable)")
    parser.add_argument("--all", action="store_true", help="build every asset this tool owns")
    parser.add_argument("--force", action="store_true", help="overwrite approved assets")


class Manifest:
    def __init__(self, path=PATH):
        self.path = path
        with open(path) as f:
            data = json.load(f)
        self.comment = data.get("_comment", "")
        self.assets = data.get("assets", {})
        self.hand_made = data.get("hand_made", [])

    def status(self, file):
        """[file]'s status: approved, draft, or "" when the manifest doesn't
        list it."""
        entry = self.assets.get(file)
        return entry.get("status", "") if isinstance(entry, dict) else ""

    def approved_in(self, files):
        return [file for file in files if self.status(file) == APPROVED]

    def needs_build(self, files):
        """Whether an asset with [files] is still to be built: one of them is
        missing, not in the manifest, or a draft."""
        return any(not os.path.exists(abs_path(file)) or self.status(file) != APPROVED for file in files)

    def plan(self, owned, targets, all_, force):
        """Which of [owned] (each asset id the tool owns to the files it
        writes) a run builds: [targets] if any are named, every asset with
        [all_], else those needs_build() picks. Returns (build, refused,
        unknown): the ids to build, in [owned]'s order; the ids that would
        overwrite an approved file without [force]; targets the tool
        doesn't own."""
        unknown = [target for target in targets if target not in owned]
        build, refused = [], []
        for asset_id, files in owned.items():
            named = all_ or asset_id in targets
            if not named and (targets or not self.needs_build(files)):
                continue
            if not force and self.approved_in(files):
                refused.append(asset_id)
            else:
                build.append(asset_id)
        return build, refused, unknown

    def select(self, prog, owned, args):
        """plan() for the tool [prog] on its parsed [args] (see
        add_arguments()); prints what it builds and returns the ids, or
        exits non-zero with the reasons."""
        build, refused, unknown = self.plan(owned, args.only, args.all, args.force)
        errors = [f"no asset \"{asset_id}\" (expected one of {', '.join(owned)})" for asset_id in unknown]
        for asset_id in refused:
            approved = self.approved_in(owned[asset_id])
            what = "is approved" if len(approved) == len(owned[asset_id]) \
                else f"has approved files ({', '.join(approved)})"
            errors.append(f"{asset_id} {what}; not overwriting it without --force")
        if errors:
            sys.exit("\n".join(f"{prog}: {error}" for error in errors))
        if not build:
            print(f"{prog}: nothing to build (every asset is approved; name one with --only ID, "
                  "and add --force to rebuild an approved one)")
        elif not args.only and not args.all:
            print(f"{prog}: building the missing or draft assets: {', '.join(build)}")
        return build

    def record(self, files, tool, details=None):
        """Lists each of [files] (written by [tool], a res:// path) that the
        manifest doesn't know as a draft, sets [details] (a dict of other
        keys) on each of their entries, and writes the manifest if that
        changed it. A status is never changed."""
        changed = False
        for file in files:
            if file in self.hand_made:
                continue
            if file not in self.assets:
                self.assets[file] = {"tool": tool, "status": DRAFT}
                changed = True
            for key, value in (details or {}).items():
                if key not in ENTRY_KEYS and self.assets[file].get(key) != value:
                    self.assets[file][key] = value
                    changed = True
        if changed:
            self.save()

    def text(self):
        """The manifest as it is written: one entry per line, sorted by path."""
        lines = [f"\t\t{dump(file)}: {entry_text(self.assets[file])}" for file in sorted(self.assets)]
        made = [f"\t\t{dump(file)}" for file in sorted(self.hand_made)]
        return ("{\n\t\"_comment\": " + dump(self.comment) + ",\n\t\"assets\": {\n" + ",\n".join(lines)
                + "\n\t},\n\t\"hand_made\": [\n" + ",\n".join(made) + "\n\t]\n}\n")

    def save(self):
        with open(self.path, "w") as out:
            out.write(self.text())
        print(f"updated {res_path(self.path)}")


def dump(value):
    return json.dumps(value, ensure_ascii=False)


def entry_text(entry):
    keys = [key for key in ENTRY_KEYS if key in entry] + sorted(key for key in entry if key not in ENTRY_KEYS)
    return "{" + ", ".join(f"{dump(key)}: {dump(entry[key])}" for key in keys) + "}"


def self_test():
    """Checks plan() and that text() writes the committed manifest as it is
    (tests/assets/test_asset_tools.gd runs this, as the GDScript twin's tests
    check the same)."""
    errors = []
    with open(PATH) as f:
        if f.read() != Manifest().text():
            errors.append("the manifest does not round-trip")
    manifest = Manifest()
    approved, draft = "res://assets/mossbrook_items/cog.glb", "res://assets/mossbrook_items/gadget.glb"
    unlisted, missing = "res://assets/mossbrook_items/food.glb", "res://assets/mossbrook_items/not_built_yet.glb"
    manifest.assets = {approved: {"tool": "t", "status": APPROVED}, draft: {"tool": "t", "status": DRAFT}}
    owned = {"approved": [approved], "draft": [draft], "unlisted": [unlisted], "missing": [missing]}
    cases = [
        (([], False, False), (["draft", "unlisted", "missing"], [], [])),
        ((["draft"], False, False), (["draft"], [], [])),
        ((["approved", "nope"], False, False), ([], ["approved"], ["nope"])),
        ((["approved"], False, True), (["approved"], [], [])),
        (([], True, False), (["draft", "unlisted", "missing"], ["approved"], [])),
    ]
    for (targets, all_, force), expected in cases:
        got = manifest.plan(owned, targets, all_, force)
        if got != expected:
            errors.append(f"plan({targets}, all={all_}, force={force}) gave {got}, not {expected}")
    if manifest.plan({"piece": [approved, missing]}, [], False, False) != ([], ["piece"], []):
        errors.append("an asset with an approved file is not guarded without a target")
    # Details, such as a generated asset's provenance, are set on new and
    # known entries alike, and never change a status.
    manifest.save = lambda: None
    source = {"batch": "hair_01", "id": "crop", "variant": 2, "image_sha256": "ab" * 32}
    manifest.record([approved, unlisted], "res://tools/blender/cleanup_generated.py", source)
    if manifest.assets[approved] != {"tool": "t", "status": APPROVED, **source}:
        errors.append(f"record() with details gave {manifest.assets[approved]} for an approved file")
    if manifest.assets[unlisted] != {"tool": "res://tools/blender/cleanup_generated.py", "status": DRAFT, **source}:
        errors.append(f"record() with details gave {manifest.assets[unlisted]} for a new file")
    line = entry_text(manifest.assets[unlisted])
    expected = ('{"tool": "res://tools/blender/cleanup_generated.py", "status": "draft", "batch": "hair_01", '
                f'"id": "crop", "image_sha256": "{"ab" * 32}", "variant": 2}}')
    if line != expected:
        errors.append(f"an entry with details is written as {line}, not {expected}")
    return errors


if __name__ == "__main__":
    problems = self_test()
    sys.exit("\n".join(f"asset_manifest.py: {problem}" for problem in problems) if problems else 0)

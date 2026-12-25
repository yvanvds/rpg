#!/usr/bin/env python3
"""CI's cache of imported assets (#343; .github/workflows/ci.yml; CLAUDE.md,
"CI"): what Godot made of the assets, .godot/imported/, is kept between runs,
so that a run imports only the assets that changed.

    tools/ci_import_cache.py key     # the cache's key, for $GITHUB_OUTPUT
    tools/ci_import_cache.py keep    # after the cache is restored, before the import
    tools/ci_import_cache.py stamp   # after the import, before the cache is saved

A cache is older than the checkout it is used for, or comes from another branch,
and it must never make a run green that would be red without it. So nothing in
it is trusted: `keep` deletes every imported file of which it can't show that
an import of this checkout would make it again, and Godot then imports those
assets as it does without a cache. `stamp` writes down (STAMP, in the cache)
what each imported file was made from, and its own checksum. An imported file
stays only when all of this is still the same:

- **the asset and its .import file**, byte for byte. Of an asset that is gone,
  or that Godot no longer sees (.gdignore), nothing stays. (Godot itself would
  miss a changed .import file here, because it compares it with
  .godot/editor/filesystem_cache*, which isn't kept.)
- **the imported file itself**: damaged or missing, the asset is imported anew.
- **what else decides on an import** (recipe()): the Godot version, the addons
  and the import scripts, project.godot, and this script.

And an asset stays only when it is all in one file. One that reads other files
(a .gltf with its .bin, a .glsl with its includes, a .glb whose .import names a
material) is imported in every run, which takes a few seconds for all of them.

Nothing but .godot/imported/ is kept: Godot makes its lists of files, classes
and uids anew in every run, and no script is ever in the cache.
"""

import argparse
import hashlib
import json
import os
import platform
import re
import shutil
import subprocess
import sys

from check_scripts import REPO, asset_settings

PROG = "ci_import_cache.py"
IMPORTED = os.path.join(REPO, ".godot", "imported")
STAMP = "ci_import_cache.json"

# The assets that are all in one file, by extension.
ONE_FILE = (".glb", ".jpeg", ".jpg", ".mp3", ".ogg", ".otf", ".png", ".svg", ".ttf", ".wav", ".webp")
# A script that takes part in the import, outside addons/.
IMPORT_SCRIPT = re.compile(rb"\bextends\s+(EditorImportPlugin|EditorScene\w+|GLTFDocumentExtension|ImageFormatLoader\w*"
                           rb"|ResourceImporter\w*)\b")
# The sections of project.godot that no import reads and that change often. Any
# other change there makes every asset be imported anew.
NO_IMPORT_SETTINGS = ("input", "layer_names", "rpg", "shader_globals")


def read(path):
    with open(path, "rb") as f:
        return f.read()


def digest(*parts):
    """The checksum of [parts], each bytes, and of where each ends."""
    total = hashlib.sha256()
    for part in parts:
        total.update(b"%d:" % len(part))
        total.update(part)
    return total.hexdigest()


def project_files():
    """Every file in the repo, sorted, but not the .uid files: Godot makes the ones
    that are missing."""
    found = []
    for folder, folders, names in os.walk(REPO):
        folders[:] = [name for name in folders if name not in (".git", ".godot", "__pycache__")]
        found += [os.path.relpath(os.path.join(folder, name), REPO) for name in names if not name.endswith(".uid")]
    return sorted(found)


def import_settings(text):
    """project.godot's [text] without the sections in NO_IMPORT_SETTINGS."""
    kept, section = [], ""
    for line in text.splitlines():
        header = re.fullmatch(r"\[(\w+)\]", line.strip())
        section = header.group(1) if header else section
        if section not in NO_IMPORT_SETTINGS:
            kept.append(line)
    return "\n".join(kept)


def recipe(godot):
    """The checksum of all that decides on every import, besides the asset."""
    version = subprocess.run([godot, "--version"], stdout=subprocess.PIPE, check=True).stdout
    parts = [version, f"{platform.system()} {platform.machine()}".encode(),
             read(os.path.abspath(__file__)),
             import_settings(read(os.path.join(REPO, "project.godot")).decode()).encode()]
    for path in project_files():
        in_addons = path.startswith("addons" + os.sep)
        if in_addons or path.endswith(".gd"):
            data = read(os.path.join(REPO, path))
            if in_addons or IMPORT_SCRIPT.search(data):
                parts += [path.encode(), data]
    return digest(*parts)


def made_from(source):
    """The checksum of the asset [source] and its .import file, or None when
    the asset reads other files too."""
    data, settings = (read(os.path.join(REPO, path)) for path in (source, source + ".import"))
    if not source.lower().endswith(ONE_FILE):
        return None
    # A .glb starts with its JSON, whose length is at byte 12.
    if source.lower().endswith(".glb") and b'"uri"' in data[20:20 + int.from_bytes(data[12:16], "little")]:
        return None
    named = set(re.findall(rb'"((?:res|uid)://[^"]*)"', settings.split(b"[deps]")[-1]))
    named -= {b"res://" + source.encode()}
    if any(not name.startswith(b"res://.godot/imported/") for name in named):
        return None
    return digest(source.encode(), data, settings)


def assets():
    """What each asset that can stay in the cache is made from: {path: checksum}."""
    found = {}
    for settings in asset_settings():
        source = settings.removesuffix(".import")
        if os.path.isfile(os.path.join(REPO, source)):
            checksum = made_from(source)
            if checksum is not None:
                found[source] = checksum
    return found


def imported_files():
    return sorted(os.listdir(IMPORTED)) if os.path.isdir(IMPORTED) else []


def key(godot):
    """A cache of exactly these assets has the key; one of others, but made in
    the same way, has the prefix."""
    prefix = f"imported-{recipe(godot)[:20]}-"
    print(f"prefix={prefix}")
    print(f"key={prefix}{digest(json.dumps(assets(), sort_keys=True).encode())[:20]}")
    return 0


def proven(godot):
    """The files in the cache that an import of this checkout would make again:
    {asset: its files}."""
    try:
        with open(os.path.join(IMPORTED, STAMP), encoding="utf-8") as f:
            stamped = json.load(f)
        if stamped["recipe"] != recipe(godot):
            print(f"{PROG}: the cache was made in another way (Godot, addons or project settings)")
            return {}
        now = assets()
        found = {}
        for source, entry in stamped["assets"].items():
            files = entry["files"]
            if source in now and entry["made_from"] == now[source] and files and all(
                    os.path.isfile(os.path.join(IMPORTED, name))
                    and digest(read(os.path.join(IMPORTED, name))) == checksum
                    for name, checksum in files.items()):
                found[source] = list(files)
        return found
    except FileNotFoundError:
        print(f"{PROG}: there is no cache")
    except (AttributeError, KeyError, TypeError, ValueError) as error:
        print(f"{PROG}: the cache's {STAMP} is damaged ({error!r})")
    return {}


def keep(godot):
    found = proven(godot)
    kept = {name for files in found.values() for name in files}
    dropped = [name for name in imported_files() if name not in kept]
    for name in dropped:
        path = os.path.join(IMPORTED, name)
        if os.path.isdir(path) and not os.path.islink(path):
            shutil.rmtree(path)
        else:
            os.remove(path)
    anew = [source for source in assets() if source not in found]
    print(f"{PROG}: kept the import of {len(found)} of {len(asset_settings())} assets, and deleted {len(dropped)} files")
    print(f"{PROG}: Godot imports the assets that read other files, and {len(anew)} more:",
          *(anew[:100] + ["..."] * (len(anew) > 100)), sep="\n  ")
    return 0


def stamp(godot):
    # An import that changes the checkout (it writes out a texture that a model
    # holds and that isn't committed, say) wouldn't do so with this cache. The
    # .uid file of a script is no part of it: Godot makes that in every run.
    status = subprocess.run(["git", "status", "--porcelain", "--untracked-files=all"], cwd=REPO, stdout=subprocess.PIPE,
                            check=True).stdout.decode(errors="replace")
    changed = [line for line in status.splitlines() if not re.fullmatch(r'\?\? "?.*\.uid"?', line)]
    if changed:
        print(f"::warning::The import changed files of the project, so CI doesn't keep it: {', '.join(changed[:10])}",
              file=sys.stderr)
        print("save=false")
        return 0
    files = imported_files()
    found = {}
    for source, checksum in assets().items():
        # Godot's name for them (ResourceFormatImporter::get_import_base_path()).
        start = f"{os.path.basename(source)}-{hashlib.md5(b'res://' + source.encode()).hexdigest()}."
        mine = [name for name in files if name.startswith(start)]
        if start + "md5" in mine and len(mine) > 1:
            found[source] = {"made_from": checksum,
                             "files": {name: digest(read(os.path.join(IMPORTED, name))) for name in mine}}
    with open(os.path.join(IMPORTED, STAMP), "w", encoding="utf-8") as f:
        json.dump({"recipe": recipe(godot), "assets": found}, f, indent=1, sort_keys=True)
    size = sum(os.path.getsize(os.path.join(IMPORTED, name)) for name in imported_files())
    print(f"{PROG}: {len(found)} assets can stay in the cache; it is {size / 1e6:.0f} MB", file=sys.stderr)
    print("save=true")
    return 0


def main():
    parser = argparse.ArgumentParser(prog=PROG, description=__doc__.splitlines()[0])
    parser.add_argument("command", choices=("key", "keep", "stamp"))
    parser.add_argument("--godot", default="godot", help="the Godot that imports (default: the one on PATH)")
    args = parser.parse_args()
    return {"key": key, "keep": keep, "stamp": stamp}[args.command](args.godot)


if __name__ == "__main__":
    sys.exit(main())

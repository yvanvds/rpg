"""Prompt batches for the AI asset pipeline (docs/ASSET_PIPELINE.md): the
batch format, its validation, and what every pipeline script shares.

A batch is asset_batches/<batch>.json:

    {
        "batch": "props_01",             # the file's name, without .json
        "description": "…",
        "assets": [
            {
                "id": "oak_stool",       # [a-z][a-z0-9_]*, unique in the batch
                "kind": "furniture",     # a kind in kinds.json
                "prompt": "…",           # the subject, in plain words
                "style": "painterly_v5", # a style block in styles.json
                "framing": "prop_3q",    # a framing preset there
                "variants": 4,           # images to make, 1 to 16
                "seed": 1000,            # variant n (from 1) uses seed + n - 1
                "size_m": 0.45,          # optional, models only: the longest side, metres
                "triangles": 2000,       # optional, models only: LOD0's triangle ceiling
                "note": "…"              # optional: for people, not the model
            }
        ]
    }

Variant n of asset ID is the image <out>/<batch>/ID_n.png. A kind that
makes a model (kinds.json) turns it into the model
<out>/<batch>/models/ID_n.glb (Draco-compressed; Pixal3D's raw output is
<out>/<batch>/models_raw/ID_n.glb); a kind that makes a texture (bark, a
leaf cluster) never becomes a model: a cut-out's background matte is
<out>/<batch>/mattes/ID_n.png, and finish_textures.py makes the texture.
The raw outputs live under <out>: by default $RPG_ASSET_DATA, or
asset_runs/ in the repo (which git and Godot ignore) when that is not set.
The kept images can't be made again, so keep them out of the checkout,
where `git clean -fdx` would delete them: set RPG_ASSET_DATA (to
~/rpg-asset-data, say). Only the cleaned assets that
tools/blender/cleanup_generated.py and finish_textures.py write are
committed.

A kind or a framing preset marked "retired" (kinds.json, styles.json; the
hair and beard busts, #232) stays only for the records that name it: a
batch that is only read (to cull, clean or record it) may name one, but a
batch generate_images.py makes and a new queue request may not.

Standard library only, so --dry-run runs anywhere, without a GPU, and
inside Blender's Python.
"""

import argparse
import hashlib
import json
import os
import re
import sys

PIPELINE_DIR = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(PIPELINE_DIR, "..", ".."))
STYLES_PATH = os.path.join(PIPELINE_DIR, "styles.json")
KINDS_PATH = os.path.join(PIPELINE_DIR, "kinds.json")
# Where the raw outputs go: $RPG_ASSET_DATA, else asset_runs/ in the repo.
DATA_ENV = "RPG_ASSET_DATA"
REPO_RUNS = os.path.join(REPO, "asset_runs")
DEFAULT_OUT = os.path.abspath(os.path.expanduser(os.environ.get(DATA_ENV) or REPO_RUNS))
MANIFEST = "manifest.json"
MODELS = "models"
RAW_MODELS = "models_raw"
MATTES = "mattes"
# Claude's cull log, and where cull.py moves the dropped images.
CULL_LOG = "cull.json"
CULLED = "culled"
# The true-or-false settings of a kind that makes a model (kinds.json).
MODEL_FLAGS = ("square_up", "round_up", "ghost")
# What a kind makes (kinds.json), and what finish_textures.py does to a
# texture kind's image.
MAKES = ("model", "texture")
FINISHES = ("tile", "cut_out")
# The batch entry keys that only a model kind takes.
MODEL_ONLY_KEYS = ("size_m", "triangles")

ID_PATTERN = re.compile(r"^[a-z][a-z0-9_]*$")
MAX_ID = 48
MAX_PROMPT = 600
MAX_VARIANTS = 16
MAX_SEED = 2 ** 31 - 1
# A batch entry's own triangle ceiling (cleanup_generated.py's MIN_TRIANGLES
# is the floor).
MIN_TRIANGLES = 12
MAX_TRIANGLES = 100000
BATCH_KEYS = {"batch", "description", "assets"}
ASSET_KEYS = {"id", "kind", "prompt", "style", "framing", "variants", "seed", "size_m", "triangles", "note"}
REQUIRED_ASSET_KEYS = ("id", "kind", "prompt", "style", "framing", "variants", "seed")


class BatchError(Exception):
    """A batch (or the pipeline's own config) that is not valid; [errors]
    lists every problem found, one line each."""

    def __init__(self, path, errors):
        self.path = path
        self.errors = errors
        super().__init__("\n".join(f"{path}: {error}" for error in errors))


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        raise BatchError(path, ["no such file"])
    except json.JSONDecodeError as e:
        raise BatchError(path, [f"not valid JSON: {e.msg} (line {e.lineno}, column {e.colno})"])


class Config:
    """styles.json and kinds.json."""

    def __init__(self, styles_path=STYLES_PATH, kinds_path=KINDS_PATH):
        styles = read_json(styles_path)
        kinds = read_json(kinds_path)
        self.style_blocks = styles.get("style_blocks", {})
        self.framings = styles.get("framing_presets", {})
        self.forbidden = [term.lower() for term in styles.get("forbidden_terms", [])]
        self.concrete = [term.lower() for term in styles.get("concrete_terms", [])]
        self.kinds = kinds.get("kinds", {})
        errors = []
        # Problems that don't stop a run; load_or_exit() prints them.
        self.warnings = []
        for name, block in self.style_blocks.items():
            for term in self.forbidden_in(block.get("text", "")):
                errors.append(f"style block \"{name}\" names \"{term}\"")
            for term in self.concrete_in(block.get("text", "")):
                self.warnings.append(f"style block \"{name}\" names \"{term}\", a concrete thing: the model "
                                     "would put it into every asset; name materials and parts in each "
                                     "asset's prompt instead")
        for name, framing in self.framings.items():
            if not isinstance(framing.get("retired", False), bool):
                errors.append(f"framing preset \"{name}\": \"retired\" must be true or false")
            for key in ("template", "lighting"):
                for term in self.forbidden_in(framing.get(key, "")):
                    errors.append(f"framing preset \"{name}\" names \"{term}\"")
            if framing.get("template", "").count("{subject}") != 1:
                errors.append(f"framing preset \"{name}\": its template must hold {{subject}} once")
            for kind in framing.get("kinds", []):
                if kind not in self.kinds:
                    errors.append(f"framing preset \"{name}\" names an unknown kind \"{kind}\"")
        if errors:
            raise BatchError(styles_path, errors)
        kind_errors = []
        for name, kind in self.kinds.items():
            if not isinstance(kind.get("retired", False), bool):
                kind_errors.append(f"kind \"{name}\": \"retired\" must be true or false")
            makes = kind.get("makes")
            if makes not in MAKES:
                kind_errors.append(f"kind \"{name}\": \"makes\" is {json.dumps(makes)}; it must be one of "
                                   f"{', '.join(MAKES)}")
            elif makes == "model":
                kind_errors.extend(f"kind \"{name}\": \"{flag}\" must be true or false"
                                   for flag in MODEL_FLAGS if not isinstance(kind.get(flag, False), bool))
            elif makes == "texture":
                if kind.get("finish") not in FINISHES:
                    kind_errors.append(f"kind \"{name}\": \"finish\" is {json.dumps(kind.get('finish'))}; it must "
                                       f"be one of {', '.join(FINISHES)}")
                size = kind.get("texture_size")
                if not _is_int(size) or not 16 <= size <= 8192:
                    kind_errors.append(f"kind \"{name}\": \"texture_size\" must be a whole number of pixels "
                                       "from 16 to 8192")
        if kind_errors:
            raise BatchError(kinds_path, kind_errors)

    def makes(self, kind):
        """What the kind named [kind] makes: "model" or "texture"."""
        return self.kinds[kind]["makes"]

    def kind_retired(self, kind):
        """Whether the kind named [kind] is retired: kept only for the
        records that name it."""
        return self.kinds.get(kind, {}).get("retired", False) is True

    def framing_retired(self, framing):
        """Whether the framing preset named [framing] is retired."""
        return self.framings.get(framing, {}).get("retired", False) is True

    def forbidden_in(self, text):
        """The forbidden terms (names of games, studios and artists, and
        "in the style of") in [text], matched whole-word, ignoring case."""
        return _terms_in(text, self.forbidden)

    def concrete_in(self, text):
        """The concrete things (materials, plants, parts) from
        concrete_terms in [text], which a style block must never name."""
        return _terms_in(text, self.concrete)

    def prompt(self, asset):
        """The full text-to-image prompt for [asset]: the framing's template
        around the asset's prompt, the framing's lighting, then the style
        block."""
        framing = self.framings[asset["framing"]]
        subject = asset["prompt"].strip().rstrip(".")
        return " ".join([framing["template"].replace("{subject}", subject), framing["lighting"],
                         self.style_blocks[asset["style"]]["text"]])


def _terms_in(text, terms):
    """The [terms] in [text], matched whole-word, ignoring case."""
    lowered = text.lower()
    found = [term for term in terms
             if re.search(r"(?<![a-z0-9])" + re.escape(term) + r"(?![a-z0-9])", lowered)]
    # "style of" inside "in the style of" is one mistake, not two.
    return [term for term in found if not any(term != other and term in other for other in found)]


class Batch:
    def __init__(self, path, data, config):
        self.path = path
        self.name = data["batch"]
        self.description = data.get("description", "")
        self.assets = data["assets"]
        self.config = config

    def images(self, makes=None):
        """Every image the batch makes, in order: dicts with the asset, the
        variant number (from 1), the seed, the file stem (ID_n) and the
        prompt. With [makes] ("model" or "texture"), only the images of the
        kinds that make that."""
        out = []
        for asset in self.assets:
            if makes is not None and self.config.makes(asset["kind"]) != makes:
                continue
            prompt = self.config.prompt(asset)
            for n in range(1, asset["variants"] + 1):
                out.append({"asset": asset, "variant": n, "seed": asset["seed"] + n - 1,
                            "stem": f"{asset['id']}_{n}", "prompt": prompt})
        return out

    def image(self, stem):
        for image in self.images():
            if image["stem"] == stem:
                return image
        return None

    def run_dir(self, out):
        return os.path.join(out, self.name)


def load(path, config=None, allow_retired=True):
    """The batch at [path], validated; raises BatchError listing every
    problem. With [allow_retired] false, a retired kind or framing is one
    (a batch to make, not only to read)."""
    config = config or Config()
    data = read_json(path)
    errors = validate(data, config, os.path.splitext(os.path.basename(path))[0], allow_retired)
    if errors:
        raise BatchError(path, errors)
    return Batch(path, data, config)


def validate(data, config, expected_name, allow_retired=True):
    """Every problem with the batch [data], as messages; empty when it is
    valid. With [allow_retired] false, a retired kind or framing is one."""
    if not isinstance(data, dict):
        return ["the batch must be a JSON object"]
    errors = []
    for key in sorted(set(data) - BATCH_KEYS):
        errors.append(f"unknown key \"{key}\" (expected {', '.join(sorted(BATCH_KEYS))})")
    if data.get("batch") != expected_name:
        errors.append(f"\"batch\" is {json.dumps(data.get('batch'))}; it must be the file's name, "
                      f"\"{expected_name}\"")
    if "description" in data and not isinstance(data["description"], str):
        errors.append("\"description\" must be a string")
    assets = data.get("assets")
    if not isinstance(assets, list) or not assets:
        errors.append("\"assets\" must be a non-empty list")
        return errors
    seen = set()
    for i, asset in enumerate(assets):
        where = f"assets[{i}]"
        if not isinstance(asset, dict):
            errors.append(f"{where}: must be an object")
            continue
        if isinstance(asset.get("id"), str):
            where = f"assets[{i}] ({asset['id']})"
        errors.extend(f"{where}: {error}" for error in validate_asset(asset, config, allow_retired))
        asset_id = asset.get("id")
        if isinstance(asset_id, str):
            if asset_id in seen:
                errors.append(f"{where}: the id \"{asset_id}\" is used twice")
            seen.add(asset_id)
    return errors


def _is_int(value):
    return isinstance(value, int) and not isinstance(value, bool)


def validate_asset(asset, config, allow_retired=True):
    """Every problem with the batch entry [asset]. With [allow_retired]
    false, naming a retired kind or framing is one: a record may, a new
    request or a batch to make may not."""
    errors = []
    for key in sorted(set(asset) - ASSET_KEYS):
        errors.append(f"unknown key \"{key}\" (expected {', '.join(sorted(ASSET_KEYS))})")
    for key in REQUIRED_ASSET_KEYS:
        if key not in asset:
            errors.append(f"missing \"{key}\"")
    asset_id = asset.get("id")
    if "id" in asset and (not isinstance(asset_id, str) or not ID_PATTERN.match(asset_id)
                          or len(asset_id) > MAX_ID):
        errors.append(f"\"id\" {json.dumps(asset_id)} must be lower-case letters, digits and _, "
                      f"starting with a letter, at most {MAX_ID} characters")
    kind = asset.get("kind")
    if "kind" in asset and kind not in config.kinds:
        errors.append(f"unknown kind {json.dumps(kind)} (expected one of {', '.join(config.kinds)})")
    elif "kind" in asset and not allow_retired and config.kind_retired(kind):
        errors.append(f"the kind \"{kind}\" is retired: it stays in kinds.json only for the batches, requests "
                      "and sessions made with it, and no new asset may be made of it")
    prompt = asset.get("prompt")
    if "prompt" in asset:
        if not isinstance(prompt, str) or not prompt.strip():
            errors.append("\"prompt\" must be a non-empty string")
        else:
            if len(prompt) > MAX_PROMPT:
                errors.append(f"\"prompt\" is {len(prompt)} characters; at most {MAX_PROMPT}")
            if "{" in prompt or "}" in prompt:
                errors.append("\"prompt\" may not contain { or }")
            for term in config.forbidden_in(prompt):
                errors.append(f"\"prompt\" names \"{term}\": describe the look in our own words, "
                              "never by a game, studio or artist")
    style = asset.get("style")
    if "style" in asset and style not in config.style_blocks:
        errors.append(f"unknown style block {json.dumps(style)} "
                      f"(expected one of {', '.join(config.style_blocks)})")
    framing = asset.get("framing")
    if "framing" in asset:
        if framing not in config.framings:
            errors.append(f"unknown framing preset {json.dumps(framing)} "
                          f"(expected one of {', '.join(config.framings)})")
        else:
            if not allow_retired and config.framing_retired(framing):
                errors.append(f"the framing preset \"{framing}\" is retired: it stays in styles.json only for "
                              "the batches, requests and sessions made with it, and no new image may be made "
                              "with it")
            if kind in config.kinds and kind not in config.framings[framing].get("kinds", []):
                errors.append(f"framing preset \"{framing}\" is not for {kind} "
                              f"(it is for {', '.join(config.framings[framing].get('kinds', []))})")
    variants = asset.get("variants")
    if "variants" in asset and (not _is_int(variants) or not 1 <= variants <= MAX_VARIANTS):
        errors.append(f"\"variants\" {json.dumps(variants)} must be a whole number from 1 to {MAX_VARIANTS}")
    seed = asset.get("seed")
    if "seed" in asset and (not _is_int(seed) or not 0 <= seed or
                            (_is_int(variants) and seed + max(variants, 1) - 1 > MAX_SEED)):
        errors.append(f"\"seed\" {json.dumps(seed)} must be a whole number from 0 to {MAX_SEED} "
                      "(less the variants)")
    if kind in config.kinds and config.makes(kind) != "model":
        for key in MODEL_ONLY_KEYS:
            if key in asset:
                errors.append(f"\"{key}\" is only for a kind that makes a model; {kind} makes a "
                              f"{config.makes(kind)}")
    if "size_m" in asset:
        size = asset["size_m"]
        if isinstance(size, bool) or not isinstance(size, (int, float)) or not 0 < size <= 50:
            errors.append(f"\"size_m\" {json.dumps(size)} must be a number of metres above 0, at most 50")
    if "triangles" in asset and (not _is_int(asset["triangles"])
                                 or not MIN_TRIANGLES <= asset["triangles"] <= MAX_TRIANGLES):
        errors.append(f"\"triangles\" {json.dumps(asset['triangles'])} must be a whole number from {MIN_TRIANGLES} "
                      f"to {MAX_TRIANGLES}")
    if "note" in asset and not isinstance(asset["note"], str):
        errors.append("\"note\" must be a string")
    return errors


# --- Shared by the scripts ------------------------------------------------------


def parser(description):
    """An argparse parser with the arguments every pipeline script takes."""
    p = argparse.ArgumentParser(description=description)
    p.add_argument("batch", help="the batch file, e.g. asset_batches/trees_01.json")
    p.add_argument("--out", default=DEFAULT_OUT,
                   help=f"where the raw outputs go: <out>/<batch>/ (default: ${DATA_ENV}, else asset_runs/ "
                        f"in the repo; now {DEFAULT_OUT})")
    p.add_argument("--dry-run", action="store_true",
                   help="validate the batch and print the plan; needs no GPU and writes nothing")
    return p


def load_or_exit(prog, path, allow_retired=True):
    """load(), or exit with status 2 and every problem, one per line.
    Prints the config's warnings first."""
    try:
        config = Config()
        for warning in config.warnings:
            print(f"{prog}: {STYLES_PATH}: warning: {warning}", file=sys.stderr)
        return load(path, config, allow_retired)
    except BatchError as e:
        lines = [f"{prog}: {e.path}: {error}" for error in e.errors]
        lines.append(f"{prog}: the batch is not valid; nothing was done")
        print("\n".join(lines), file=sys.stderr)
    sys.exit(2)


def ensure_dir(path):
    """Creates [path]. A directory made under the repo's asset_runs/ gets a
    .gdignore, so Godot never imports the raw outputs."""
    os.makedirs(path, exist_ok=True)
    root = os.path.abspath(REPO_RUNS)
    if os.path.abspath(path).startswith(root) and os.path.isdir(root):
        marker = os.path.join(root, ".gdignore")
        if not os.path.exists(marker):
            open(marker, "w").close()


def read_manifest(run_dir):
    """The run manifest generate_images.py writes, or an empty one."""
    path = os.path.join(run_dir, MANIFEST)
    if not os.path.exists(path):
        return {"images": {}}
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write_manifest(run_dir, manifest):
    path = os.path.join(run_dir, MANIFEST)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=1, sort_keys=True)
        f.write("\n")
    os.replace(tmp, path)


def fingerprint(image, settings):
    """What an image was made from: its prompt, seed and the generator's
    settings. A rerun remakes an image only when this changes."""
    text = json.dumps({"prompt": image["prompt"], "seed": image["seed"], **settings}, sort_keys=True)
    return hashlib.sha256(text.encode("utf-8")).hexdigest()[:16]


def kept_images(batch, run_dir, makes=None):
    """The batch's images that are in [run_dir] (the ones the culling kept),
    in batch order; with [makes], only those of the kinds that make that."""
    return [image for image in batch.images(makes)
            if os.path.exists(os.path.join(run_dir, image["stem"] + ".png"))]


def summary(batch):
    images = batch.images()
    kinds = {}
    for asset in batch.assets:
        kinds[asset["kind"]] = kinds.get(asset["kind"], 0) + 1
    return (f"batch {batch.name}: {len(batch.assets)} assets "
            f"({', '.join(f'{n} {kind}' for kind, n in kinds.items())}), {len(images)} images")

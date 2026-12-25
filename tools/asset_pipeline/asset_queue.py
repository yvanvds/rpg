#!/usr/bin/env python3
"""The asset request queue and the triage verdicts that feed it
(docs/ASSET_PIPELINE.md, "Queue and triage"; docs/design/art-direction.md,
"Queue and triage", #132, #133).

    python3 tools/asset_pipeline/asset_queue.py add [FILE] --source '#N' [flags] [--dry-run]
    python3 tools/asset_pipeline/asset_queue.py apply-reviews [--dry-run]
    python3 tools/asset_pipeline/asset_queue.py tally
    python3 tools/asset_pipeline/asset_queue.py session NAME [--dry-run]
    python3 tools/asset_pipeline/asset_queue.py list [--all]
    python3 tools/asset_pipeline/asset_queue.py estimate [--extensions-archive] [--price USD_PER_HOUR] [--json]
    python3 tools/asset_pipeline/asset_queue.py record-session NAME --gpu GPU [--images-log FILE]
        [--models-log FILE] [--cleanup-report FILE] [--step STEP=TIME[/COUNT]]... [--dry-run]

Four files, each validated by every command before it does anything:

- asset_batches/queue.json, the queue: {"_comment": "…", "requests": [...]}.
  A request is an asset entry in the batch format (batch.py) plus:
  "reason" (new, reroll or reprompt); "source" ("#N", the issue, or
  "<batch>/<id>_<n>", the verdict it came from); "replaces" ("<batch>/<id>",
  the asset a reroll or reprompt makes again; only for those); "review_note"
  (the owner's note, optional); "needs_prompt" (true: a reprompt whose
  prompt Claude has not rewritten yet; only for a reprompt); "session" (the
  batch that took it; absent while it waits). An id is used once among the
  waiting requests, and once in each session. A waiting request may not
  name a retired kind or framing (batch.py); a taken one may (#232).
- tools/asset_pipeline/review_tags.json, the triage vocabulary: each tag's
  action (approve, reroll, reprompt, tally, drop), whether it needs a
  note, and the tally threshold.
- tools/asset_reviews.json, the verdicts: {"_comment": "…", "verdicts":
  {"<batch>/<id>_<n>": {"tag", "note", "in_source_image", "date", "files",
  "applied", "previous"}}}. "files" are the asset's cleaned files (res://
  paths); "applied" is the date apply-reviews carried the verdict out
  (absent until then); "previous" lists the verdicts this one replaced,
  oldest first.
- tools/asset_pipeline/timings.json, the figures estimate uses (#134): each
  step's starting range of seconds per unit, the GPU price and storage
  ranges, and the sessions record-session logged, whose medians replace
  the starting figures.

What each command does is in its help, and in the runbook. Every command
takes --dry-run, which prints what it would do and writes nothing, and
--root DIR, the project the files and res:// paths are in (the tests point
it at scratch copies).

Standard library only, so it runs anywhere.
"""

import argparse
import copy
import datetime
import json
import os
import re
import statistics
import sys

PIPELINE_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, PIPELINE_DIR)
import batch as batches  # noqa: E402

sys.path.insert(0, os.path.join(batches.REPO, "tools", "blender"))
import asset_manifest  # noqa: E402

PROG = "asset_queue.py"
TAGS_PATH = os.path.join(PIPELINE_DIR, "review_tags.json")
TIMINGS_PATH = os.path.join(PIPELINE_DIR, "timings.json")
# Where the files are, under --root.
QUEUE = os.path.join("asset_batches", "queue.json")
REVIEWS = os.path.join("tools", "asset_reviews.json")
MANIFEST = os.path.join("tools", "asset_manifest.json")
BATCHES = "asset_batches"
QUEUE_NAME = "queue"

REASONS = ("new", "reroll", "reprompt")
ACTIONS = ("approve", "reroll", "reprompt", "tally", "drop")
REQUEUE_ACTIONS = ("reroll", "reprompt", "tally")
TALLY_PREFIX = "cleanup:"
# The order of an asset entry's keys in a written batch or request; then the
# queue's own keys.
ENTRY_ORDER = ("id", "kind", "prompt", "style", "framing", "variants", "seed", "size_m", "triangles", "note")
QUEUE_KEYS = ("reason", "source", "replaces", "review_note", "needs_prompt", "session")
VERDICT_KEYS = ("tag", "note", "in_source_image", "date", "files", "applied", "previous")
TAG_KEYS = {"action", "note_required", "description", "issue"}
# The seed of a new asset that names none.
FIRST_SEED = 1000

VARIANT_KEY = re.compile(r"^([a-z][a-z0-9_]*)/([a-z][a-z0-9_]*)_([1-9][0-9]*)$")
ASSET_REF = re.compile(r"^([a-z][a-z0-9_]*)/([a-z][a-z0-9_]*)$")
ISSUE = re.compile(r"^#[1-9][0-9]*$")
TAG_NAME = re.compile(r"^[a-z][a-z_]*(:[a-z][a-z_]*)?$")
DATE = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}$")
# timings.json.
TIMINGS_KEYS = ("_comment", "recent", "margin", "kept_per_asset", "gpu_usd_per_hour", "storage_usd", "steps",
                "sessions")
STEP_KEYS = {"per", "where", "seconds", "by_kind", "description"}
UNITS = ("session", "image", "model", "texture", "cut_out")
WHERE = ("gpu", "laptop")
SESSION_KEYS = ("date", "gpu", "batch", "extensions_archive", "steps")
CLEANUP = "cleanup"
CLEANUP_PREFIX = CLEANUP + ":"
SETUP = {False: "setup_compile", True: "setup_archive"}
# The steps estimate counts, in order; setup is one of SETUP.
STEP_ORDER = ("rent", "setup", "images", "culling", "image_to_3d", "draco", "cut_out", "fetch", CLEANUP,
              "finish_textures")
DURATION = re.compile(r"^([0-9]+(?:\.[0-9]+)?)(s|m|min|h)?$")
# The progress lines of generate_images.py and images_to_3d.py: "[i/n] … N s)",
# N the seconds since the first image.
PROGRESS = {"generate_images.py": re.compile(r"^generate_images\.py: \[([0-9]+)/([0-9]+)\] .*\(([0-9]+) s\)\s*$"),
            "images_to_3d.py": re.compile(r"^images_to_3d\.py: \[([0-9]+)/([0-9]+)\] .*?([0-9]+) s\)")}
# The line each run of the script starts its progress with.
RUN_START = {"generate_images.py": re.compile(r"^generate_images\.py: .*; [0-9]+ to make, "),
             "images_to_3d.py": re.compile(r"^images_to_3d\.py: .*; [0-9]+ to turn into models, ")}

# What a detailed prop's materials are called: these after its .glb's name
# (tools/blender/build_detailed_props.py).
MATERIAL_SUFFIXES = (".tres", "_glass.tres")
# The files of the project that can use a material, and the folders that only
# list or describe assets.
USER_TYPES = (".tscn", ".tres", ".import", ".gd", ".json")
NOT_USERS = ("docs", "tools")
RESOURCE_UID = re.compile(rb'^\[gd_resource [^\]]*\buid="(uid://[a-z0-9]+)"')

Error = batches.BatchError


def dump(value):
    return json.dumps(value, ensure_ascii=False)


def ordered(entry, order):
    return {**{key: entry[key] for key in order if key in entry},
            **{key: entry[key] for key in sorted(entry) if key not in order}}


def is_date(value):
    if not isinstance(value, str) or not DATE.match(value):
        return False
    try:
        datetime.date.fromisoformat(value)
    except ValueError:
        return False
    return True


# --- Validation -----------------------------------------------------------------


def validate_tags(data):
    """Every problem with review_tags.json's [data]."""
    if not isinstance(data, dict):
        return ["the tags file must be a JSON object"]
    errors = [f"unknown key \"{key}\" (expected _comment, tally_threshold, tags)"
              for key in sorted(set(data) - {"_comment", "tally_threshold", "tags"})]
    threshold = data.get("tally_threshold")
    if not batches._is_int(threshold) or threshold < 1:
        errors.append(f"\"tally_threshold\" {dump(threshold)} must be a whole number from 1")
    tags = data.get("tags")
    if not isinstance(tags, dict) or not tags:
        return errors + ["\"tags\" must be a non-empty object"]
    for name, tag in tags.items():
        where = f"tag \"{name}\""
        if not TAG_NAME.match(name):
            errors.append(f"{where}: a tag is lower-case letters and _, with one optional \":\"")
        if not isinstance(tag, dict):
            errors.append(f"{where}: must be an object")
            continue
        errors.extend(f"{where}: unknown key \"{key}\" (expected {', '.join(sorted(TAG_KEYS))})"
                      for key in sorted(set(tag) - TAG_KEYS))
        action = tag.get("action")
        if action not in ACTIONS:
            errors.append(f"{where}: \"action\" is {dump(action)}; it must be one of {', '.join(ACTIONS)}")
        elif (action == "tally") != name.startswith(TALLY_PREFIX):
            errors.append(f"{where}: a tally tag is named {TALLY_PREFIX}<defect>, and only a tally tag is")
        if not isinstance(tag.get("note_required"), bool):
            errors.append(f"{where}: \"note_required\" must be true or false")
        if "description" in tag and not isinstance(tag["description"], str):
            errors.append(f"{where}: \"description\" must be a string")
        if "issue" in tag and (action != "tally" or not batches._is_int(tag["issue"]) or tag["issue"] < 1):
            errors.append(f"{where}: \"issue\" is only for a tally tag, and is the issue's number")
    return errors


def validate_queue(data, config):
    """Every problem with queue.json's [data]."""
    if not isinstance(data, dict):
        return ["the queue must be a JSON object"]
    errors = [f"unknown key \"{key}\" (expected _comment, requests)"
              for key in sorted(set(data) - {"_comment", "requests"})]
    requests = data.get("requests")
    if not isinstance(requests, list):
        return errors + ["\"requests\" must be a list"]
    seen = set()
    for i, request in enumerate(requests):
        where = f"requests[{i}]"
        if not isinstance(request, dict):
            errors.append(f"{where}: must be an object")
            continue
        if isinstance(request.get("id"), str):
            where = f"requests[{i}] ({request['id']})"
        errors.extend(f"{where}: {error}" for error in validate_request(request, config))
        group = (request.get("session"), request.get("id"))
        if isinstance(group[1], str) and isinstance(group[0], (str, type(None))):
            if group in seen:
                errors.append(f"{where}: the id \"{group[1]}\" is used twice "
                              + (f"in session {group[0]}" if group[0] else "among the waiting requests"))
            seen.add(group)
    return errors


def validate_request(request, config):
    """Every problem with the queue's [request]. A taken one (it has a
    "session") is a record and may name a retired kind or framing
    (batch.py); a waiting one is still to be made and may not (#232)."""
    entry = {key: value for key, value in request.items() if key not in QUEUE_KEYS}
    errors = [f"not a valid batch entry: {error}"
              for error in batches.validate_asset(entry, config, allow_retired="session" in request)]
    reason = request.get("reason")
    if reason not in REASONS:
        errors.append(f"\"reason\" is {dump(reason)}; it must be one of {', '.join(REASONS)}")
    source = request.get("source")
    if not isinstance(source, str) or not (ISSUE.match(source) or VARIANT_KEY.match(source)):
        errors.append(f"\"source\" is {dump(source)}; it must be \"#N\" (an issue) or "
                      "\"<batch>/<id>_<n>\" (a verdict)")
    if reason in ("reroll", "reprompt"):
        if not isinstance(request.get("replaces"), str) or not ASSET_REF.match(request["replaces"]):
            errors.append(f"a {reason} needs \"replaces\": \"<batch>/<id>\", the asset it makes again")
    elif "replaces" in request:
        errors.append("\"replaces\" is only for a reroll or a reprompt")
    if "needs_prompt" in request and (reason != "reprompt" or not isinstance(request["needs_prompt"], bool)):
        errors.append("\"needs_prompt\" is only for a reprompt, and is true or false")
    if "review_note" in request and not isinstance(request["review_note"], str):
        errors.append("\"review_note\" must be a string")
    if "session" in request and (not isinstance(request["session"], str)
                                 or not batches.ID_PATTERN.match(request["session"])):
        errors.append(f"\"session\" {dump(request['session'])} must be a batch's name")
    return errors


def validate_reviews(data, tags):
    """Every problem with asset_reviews.json's [data], against the
    vocabulary [tags]."""
    if not isinstance(data, dict):
        return ["the verdicts must be a JSON object"]
    errors = [f"unknown key \"{key}\" (expected _comment, verdicts)"
              for key in sorted(set(data) - {"_comment", "verdicts"})]
    verdicts = data.get("verdicts")
    if not isinstance(verdicts, dict):
        return errors + ["\"verdicts\" must be an object"]
    for key, verdict in verdicts.items():
        if not VARIANT_KEY.match(key):
            errors.append(f"\"{key}\": a verdict's key is \"<batch>/<id>_<n>\"")
        errors.extend(f"\"{key}\": {error}" for error in validate_verdict(verdict, tags, True))
    return errors


def validate_verdict(verdict, tags, current):
    """A [current] verdict's tag must be in the vocabulary, unless it was
    applied before the tag left it; a previous one's is history."""
    if not isinstance(verdict, dict):
        return ["a verdict must be an object"]
    keys = VERDICT_KEYS if current else VERDICT_KEYS[:-1]
    errors = [f"unknown key \"{key}\" (expected {', '.join(keys)})" for key in verdict if key not in keys]
    tag = verdict.get("tag")
    if not isinstance(tag, str) or not tag:
        errors.append("\"tag\" must be a tag")
    elif current and tag not in tags and "applied" not in verdict:
        errors.append(f"unknown tag \"{tag}\" (expected one of {', '.join(tags)})")
    note = verdict.get("note", "")
    if not isinstance(note, str):
        errors.append("\"note\" must be a string")
    elif current and tag in tags and tags[tag]["note_required"] and not note.strip():
        errors.append(f"a \"{tag}\" verdict needs a note")
    if not isinstance(verdict.get("in_source_image"), bool):
        errors.append("\"in_source_image\" must be true or false")
    if not is_date(verdict.get("date")):
        errors.append(f"\"date\" {dump(verdict.get('date'))} must be a date, YYYY-MM-DD")
    files = verdict.get("files")
    if not isinstance(files, list) or not all(isinstance(f, str) and f.startswith("res://") for f in files):
        errors.append("\"files\" must be a list of res:// paths")
    if "applied" in verdict and not is_date(verdict["applied"]):
        errors.append(f"\"applied\" {dump(verdict['applied'])} must be a date, YYYY-MM-DD")
    if current and "previous" in verdict:
        previous = verdict["previous"]
        if not isinstance(previous, list):
            errors.append("\"previous\" must be a list of verdicts")
        else:
            for i, old in enumerate(previous):
                errors.extend(f"previous[{i}]: {error}" for error in validate_verdict(old, tags, False))
    return errors


def is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def is_range(value):
    return (isinstance(value, list) and len(value) == 2 and all(is_number(v) and v >= 0 for v in value)
            and value[0] <= value[1])


def step_name_errors(name, steps, kinds):
    """What is wrong with [name] as a recorded step: a step of [steps], or
    cleanup:<kind>, a model kind of [kinds]."""
    if name.startswith(CLEANUP_PREFIX):
        kind = name[len(CLEANUP_PREFIX):]
        if kinds.get(kind, {}).get("makes") != "model":
            return [f"\"{name}\": the cleanup is recorded per model kind, cleanup:<kind>; "
                    f"\"{kind}\" is not a model kind"]
        return []
    if name == CLEANUP:
        return [f"\"{name}\": the cleanup is recorded per model kind, cleanup:<kind>"]
    if name not in steps:
        return [f"unknown step \"{name}\" (expected one of {', '.join(sorted(steps))}, or cleanup:<kind>)"]
    return []


def validate_timings(data, config):
    """Every problem with timings.json's [data]."""
    if not isinstance(data, dict):
        return ["the timings must be a JSON object"]
    errors = [f"unknown key \"{key}\" (expected {', '.join(TIMINGS_KEYS)})" for key in data
              if key not in TIMINGS_KEYS]
    if not batches._is_int(data.get("recent")) or data["recent"] < 1:
        errors.append("\"recent\" must be a whole number from 1")
    if not is_number(data.get("margin")) or not 0 <= data["margin"] < 1:
        errors.append("\"margin\" must be a share, from 0 to less than 1")
    kept = data.get("kept_per_asset")
    if not is_range(kept) or not all(batches._is_int(v) for v in kept) or kept[0] < 1:
        errors.append("\"kept_per_asset\" must be [low, high], whole numbers from 1")
    for key in ("gpu_usd_per_hour", "storage_usd"):
        if not is_range(data.get(key)):
            errors.append(f"\"{key}\" must be [low, high], numbers from 0")
    steps = data.get("steps")
    if not isinstance(steps, dict):
        return errors + ["\"steps\" must be an object"]
    for name in [n for n in STEP_ORDER if n != "setup"] + list(SETUP.values()):
        if name not in steps:
            errors.append(f"\"steps\" has no \"{name}\"")
    for name, step in steps.items():
        where = f"step \"{name}\""
        if name not in STEP_ORDER and name not in SETUP.values():
            errors.append(f"{where}: estimate doesn't know it")
        if not isinstance(step, dict):
            errors.append(f"{where}: must be an object")
            continue
        errors.extend(f"{where}: unknown key \"{key}\" (expected {', '.join(sorted(STEP_KEYS))})"
                      for key in sorted(set(step) - STEP_KEYS))
        if step.get("per") not in UNITS:
            errors.append(f"{where}: \"per\" must be one of {', '.join(UNITS)}")
        if step.get("where") not in WHERE:
            errors.append(f"{where}: \"where\" must be one of {', '.join(WHERE)}")
        if not is_range(step.get("seconds")):
            errors.append(f"{where}: \"seconds\" must be [low, high], numbers from 0")
        if "by_kind" in step:
            by_kind = step["by_kind"]
            if name != CLEANUP or not isinstance(by_kind, dict):
                errors.append(f"{where}: \"by_kind\" is only for the cleanup, and is an object")
            else:
                for kind, seconds in by_kind.items():
                    if config.kinds.get(kind, {}).get("makes") != "model":
                        errors.append(f"{where}: by_kind \"{kind}\" is not a model kind")
                    if not is_range(seconds):
                        errors.append(f"{where}: by_kind \"{kind}\" must be [low, high], numbers from 0")
        if "description" in step and not isinstance(step["description"], str):
            errors.append(f"{where}: \"description\" must be a string")
    sessions = data.get("sessions")
    if not isinstance(sessions, list):
        return errors + ["\"sessions\" must be a list"]
    for i, session in enumerate(sessions):
        errors.extend(f"sessions[{i}]: {error}" for error in validate_session(session, steps, config.kinds))
    return errors


def validate_session(session, steps, kinds):
    if not isinstance(session, dict):
        return ["must be an object"]
    errors = [f"unknown key \"{key}\" (expected {', '.join(SESSION_KEYS)})" for key in session
              if key not in SESSION_KEYS]
    if not is_date(session.get("date")):
        errors.append(f"\"date\" {dump(session.get('date'))} must be a date, YYYY-MM-DD")
    if not isinstance(session.get("gpu"), str) or not session["gpu"].strip():
        errors.append("\"gpu\" must name the GPU")
    if not isinstance(session.get("batch"), str) or not batches.ID_PATTERN.match(session["batch"]):
        errors.append(f"\"batch\" {dump(session.get('batch'))} must be a batch's name")
    if not isinstance(session.get("extensions_archive"), bool):
        errors.append("\"extensions_archive\" must be true or false")
    recorded = session.get("steps")
    if not isinstance(recorded, dict) or not recorded:
        return errors + ["\"steps\" must be a non-empty object"]
    for name, step in recorded.items():
        errors.extend(step_name_errors(name, steps, kinds))
        if (not isinstance(step, dict) or set(step) != {"seconds", "count"} or not is_number(step["seconds"])
                or step["seconds"] < 0 or not batches._is_int(step["count"]) or step["count"] < 1):
            errors.append(f"step \"{name}\": must be {{\"seconds\": the total, from 0, \"count\": the units, "
                          "from 1}")
    return errors


# --- The files --------------------------------------------------------------------


class Project:
    """The queue, the verdicts, the vocabulary and the asset manifest of the
    project at [root], validated."""

    def __init__(self, root, tags_path=TAGS_PATH, timings_path=TIMINGS_PATH):
        self.root = os.path.abspath(root)
        self.queue_path = os.path.join(self.root, QUEUE)
        self.reviews_path = os.path.join(self.root, REVIEWS)
        self.manifest_path = os.path.join(self.root, MANIFEST)
        self.batches_dir = os.path.join(self.root, BATCHES)
        self.config = batches.Config()
        tags = batches.read_json(tags_path)
        errors = validate_tags(tags)
        if errors:
            raise Error(tags_path, errors)
        self.tags = tags["tags"]
        self.threshold = tags["tally_threshold"]
        self.queue = batches.read_json(self.queue_path)
        errors = validate_queue(self.queue, self.config)
        if errors:
            raise Error(self.queue_path, errors)
        self.reviews = batches.read_json(self.reviews_path)
        errors = validate_reviews(self.reviews, self.tags)
        if errors:
            raise Error(self.reviews_path, errors)
        self.timings_path = os.path.abspath(timings_path)
        self.timings = batches.read_json(self.timings_path)
        errors = validate_timings(self.timings, self.config)
        if errors:
            raise Error(self.timings_path, errors)
        self.manifest = asset_manifest.Manifest(self.manifest_path)
        self.today = datetime.date.today().isoformat()

    @property
    def requests(self):
        return self.queue["requests"]

    @property
    def verdicts(self):
        return self.reviews["verdicts"]

    def waiting(self):
        return [request for request in self.requests if "session" not in request]

    def abs(self, res):
        return os.path.join(self.root, res[len("res://"):])

    def batch_path(self, name):
        return os.path.join(self.batches_dir, name + ".json")

    def batch_files(self):
        if not os.path.isdir(self.batches_dir):
            return []
        return [os.path.join(self.batches_dir, name) for name in sorted(os.listdir(self.batches_dir))
                if name.endswith(".json") and name != QUEUE_NAME + ".json"]

    def entry(self, batch_name, asset_id):
        """The batch entry of [asset_id] in batch [batch_name], as a copy."""
        path = self.batch_path(batch_name)
        if not os.path.exists(path):
            raise Error(path, [f"no batch {batch_name}, so {batch_name}/{asset_id} can't be queued again"])
        found = [asset for asset in batches.load(path, self.config).assets if asset["id"] == asset_id]
        if not found:
            raise Error(path, [f"no asset \"{asset_id}\" in batch {batch_name}"])
        return {key: value for key, value in copy.deepcopy(found[0]).items() if key in ENTRY_ORDER}

    def next_seed(self, asset_id, also=()):
        """A seed past every seed used so far for [asset_id]: in every batch
        file, every request in the queue and [also] (requests not written
        yet)."""
        used = []
        for path in self.batch_files():
            try:
                data = batches.read_json(path)
            except Error:
                continue
            assets = data.get("assets") if isinstance(data, dict) else None
            used.extend(asset for asset in assets or [] if isinstance(asset, dict))
        used.extend(self.requests)
        used.extend(also)
        ends = [asset["seed"] + max(asset.get("variants", 1), 1) - 1 for asset in used
                if asset.get("id") == asset_id and batches._is_int(asset.get("seed"))
                and batches._is_int(asset.get("variants", 1))]
        return max(ends) + 1 if ends else FIRST_SEED

    def asset_files(self, key, verdict):
        """The cleaned files of the asset [key] names: the verdict's, and
        every manifest entry whose provenance is that batch, id and variant."""
        batch_name, asset_id, n = VARIANT_KEY.match(key).groups()
        files = set(verdict.get("files", []))
        for path, entry in self.manifest.assets.items():
            variant = entry.get("variant")
            if (entry.get("batch") == batch_name and entry.get("id") == asset_id
                    and isinstance(variant, (int, float)) and int(variant) == int(n)):
                files.add(path)
        return sorted(files)

    def materials(self, files):
        """The materials beside each .glb of [files] that are the model's own
        by their name, but not in [files]: the manifest lists them as
        hand-made, without provenance (#347)."""
        found = [file[:-len(".glb")] + suffix for file in files if file.endswith(".glb")
                 for suffix in MATERIAL_SUFFIXES]
        return [file for file in found if file not in files
                and (file in self.manifest.hand_made or os.path.exists(self.abs(file)))]

    def users(self, materials, removed):
        """{material: the project's files that name it, by its path or uid},
        for each of [materials] (res:// paths), leaving out the material
        itself and the files in [removed] (absolute paths)."""
        names = {}
        for file in materials:
            names[file] = [file.encode()]
            if os.path.exists(self.abs(file)):
                with open(self.abs(file), "rb") as f:
                    uid = RESOURCE_UID.match(f.readline())
                if uid:
                    names[file].append(uid.group(1))
        users = {file: [] for file in materials}
        for folder, folders, contents in os.walk(self.root):
            # As Godot, not into hidden folders or those with a .gdignore.
            folders[:] = sorted(name for name in folders if not name.startswith(".")
                                and not (folder == self.root and name in NOT_USERS)
                                and not os.path.exists(os.path.join(folder, name, ".gdignore")))
            for name in sorted(contents):
                path = os.path.join(folder, name)
                if not name.endswith(USER_TYPES) or path in removed:
                    continue
                with open(path, "rb") as f:
                    data = f.read()
                for file in materials:
                    if path != self.abs(file) and any(re.search(re.escape(text) + rb"(?![\w.])", data)
                                                      for text in names[file]):
                        users[file].append("res://" + os.path.relpath(path, self.root).replace(os.sep, "/"))
        return users

    def queue_text(self):
        lines = [f"\t\t{dump(ordered(request, ENTRY_ORDER + QUEUE_KEYS))}" for request in self.requests]
        body = "[\n" + ",\n".join(lines) + "\n\t]" if lines else "[]"
        return "{\n\t\"_comment\": " + dump(self.queue.get("_comment", "")) + ",\n\t\"requests\": " + body + "\n}\n"

    def reviews_text(self):
        lines = [f"\t\t{dump(key)}: {dump(verdict_ordered(self.verdicts[key]))}" for key in sorted(self.verdicts)]
        body = "{\n" + ",\n".join(lines) + "\n\t}" if lines else "{}"
        return "{\n\t\"_comment\": " + dump(self.reviews.get("_comment", "")) + ",\n\t\"verdicts\": " + body + "\n}\n"


def verdict_ordered(verdict):
    out = ordered(verdict, VERDICT_KEYS)
    if "previous" in out:
        out["previous"] = [ordered(old, VERDICT_KEYS) for old in out["previous"]]
    return out


def batch_text(name, description, assets):
    lines = [f"\t\t{dump(ordered(asset, ENTRY_ORDER))}" for asset in assets]
    return ("{\n\t\"batch\": " + dump(name) + ",\n\t\"description\": " + dump(description)
            + ",\n\t\"assets\": [\n" + ",\n".join(lines) + "\n\t]\n}\n")


def write(path, text):
    """Writes [text] to [path], unless the file already holds it."""
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            if f.read() == text:
                return
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)
    print(f"updated {path}")


def describe(request):
    what = f"{request['id']} ({request['kind']}, {request['variants']} variants from seed {request['seed']})"
    if request["reason"] == "new":
        return f"{what}: new, from {request['source']}"
    return f"{what}: {request['reason']} of {request['replaces']}, from {request['source']}"


# --- The commands -----------------------------------------------------------------


def requeue(project, ref, reason, source, note, pending, overrides=None):
    """Queues the asset [ref] ("<batch>/<id>") again, for [reason] (reroll
    or reprompt), with a new seed; [pending] are the requests this run
    adds. [overrides] are entry keys that replace the entry's (add's
    flags); a reprompt given its "prompt" there is ready at once. Returns
    the message to print. An asset already waiting is not queued twice: a
    reprompt upgrades a waiting reroll of it, and [overrides] change it."""
    overrides = overrides or {}
    batch_name, asset_id = ASSET_REF.match(ref).groups()
    waiting = [r for r in project.waiting() + pending if r["id"] == asset_id]
    if waiting:
        request = waiting[0]
        if request.get("replaces") != ref:
            raise Error(project.queue_path, [f"can't queue {ref} again: a request for another asset with the id "
                                             f"\"{asset_id}\" is waiting ({describe(request)})"])
        if note:
            request["review_note"] = "; ".join(filter(None, [request.get("review_note", ""), note]))
        request.update(overrides)
        message = "already queued"
        if reason == "reprompt" and request["reason"] != "reprompt":
            request["reason"] = "reprompt"
            request["needs_prompt"] = True
            message = "already queued; now a reprompt"
        if "prompt" in overrides and request["reason"] == "reprompt":
            request.pop("needs_prompt", None)
        if overrides:
            message += f"; its {', '.join(key for key in ENTRY_ORDER if key in overrides)} replaced"
        errors = validate_request(request, project.config)
        if errors:
            raise Error(project.queue_path, [f"{ref}: {error}" for error in errors])
        return f"{message}: {describe(request)}"
    entry = project.entry(batch_name, asset_id)
    entry["seed"] = project.next_seed(asset_id, pending)
    entry.update(overrides)
    request = {**entry, "reason": reason, "source": source, "replaces": ref}
    if note:
        request["review_note"] = note
    if reason == "reprompt" and "prompt" not in overrides:
        request["needs_prompt"] = True
    errors = validate_request(request, project.config)
    if errors:
        raise Error(project.queue_path, [f"{ref}: {error}" for error in errors])
    pending.append(request)
    return f"queued {describe(request)}"


def withdraw(project, key, pending):
    """Withdraws the waiting request that makes the asset of verdict [key]
    again (its "replaces"), now that [key] is kept or dropped (#148);
    [pending] are the requests this run adds. A request another verdict on
    that asset still asks for stays. Returns the message to print, or None
    when nothing waits for the asset."""
    batch_name, asset_id, _ = VARIANT_KEY.match(key).groups()
    ref = f"{batch_name}/{asset_id}"
    found = [r for r in project.waiting() + pending if r.get("replaces") == ref]
    if not found:
        return None
    request = found[0]
    others = sorted(other for other, verdict in project.verdicts.items()
                    if other != key and VARIANT_KEY.match(other).groups()[:2] == (batch_name, asset_id)
                    and project.tags.get(verdict["tag"], {}).get("action") in REQUEUE_ACTIONS)
    if others:
        return f"leaves {describe(request)} waiting: {', '.join(others)} still asks for it"
    project.queue["requests"] = [r for r in project.requests if r is not request]
    pending[:] = [r for r in pending if r is not request]
    return f"withdraws {describe(request)}"


def flag(key):
    return "--" + key.replace("_", "-")


def cmd_add(project, args):
    pending = []
    flags = {key: getattr(args, key) for key in ENTRY_ORDER if getattr(args, key) is not None}
    if args.review_note is not None and (args.file or not args.replaces):
        raise Error(PROG, ["--review-note is only for --replaces, without a file"])
    if args.file:
        if flags:
            raise Error(PROG, [f"{', '.join(flag(key) for key in flags)}: not used with a file, whose entries "
                               "give their own keys"])
        data = batches.read_json(args.file)
        if not isinstance(data, dict) or not isinstance(data.get("assets"), list) or not data["assets"]:
            raise Error(args.file, ["must be a batch: an object with a non-empty \"assets\" list"])
        entries = data["assets"]
    elif args.replaces:
        if not ASSET_REF.match(args.replaces):
            raise Error(PROG, [f"--replaces {args.replaces}: it must be \"<batch>/<id>\""])
        if not args.source:
            raise Error(PROG, ["--source is required"])
        if "id" in flags:
            raise Error(PROG, ["--id is not used with --replaces: the request keeps the replaced asset's id"])
        reason = args.reason or ("reprompt" if "prompt" in flags else "reroll")
        if reason == "new":
            raise Error(PROG, ["--replaces is only for a reroll or a reprompt"])
        if reason == "reroll" and "prompt" in flags:
            raise Error(PROG, ["--prompt: a reroll keeps the prompt; a new prompt is a --reason reprompt"])
        print(requeue(project, args.replaces, reason, args.source, args.review_note, pending, flags))
        return finish_add(project, args, pending)
    else:
        entries = [flags]
    errors = []
    for i, entry in enumerate(entries):
        if not isinstance(entry, dict):
            errors.append(f"assets[{i}]: must be an object")
            continue
        request = {key: value for key, value in entry.items() if key != "session"}
        request.setdefault("reason", args.reason or "new")
        if args.source:
            request.setdefault("source", args.source)
        if args.replaces:
            request.setdefault("replaces", args.replaces)
        if "seed" not in request and isinstance(request.get("id"), str):
            request["seed"] = project.next_seed(request["id"], pending)
        pending.append(request)
    if errors:
        raise Error(args.file or PROG, errors)
    return finish_add(project, args, pending)


def finish_add(project, args, pending):
    added = pending
    project.queue["requests"] = project.requests + added
    errors = validate_queue(project.queue, project.config)
    if errors:
        raise Error(project.queue_path, errors)
    for request in added:
        print(f"adds {describe(request)}")
    if args.dry_run:
        print("dry run; nothing written")
        return 0
    write(project.queue_path, project.queue_text())
    return 0


def cmd_apply_reviews(project, args):
    todo = [(key, project.verdicts[key]) for key in sorted(project.verdicts)
            if "applied" not in project.verdicts[key]]
    if not todo:
        print("no verdicts to apply")
        return 0
    pending, remove, errors = [], [], []
    materials = {}
    manifest_changed = False
    for key, verdict in todo:
        tag = verdict["tag"]
        action = project.tags[tag]["action"]
        batch_name, asset_id, _ = VARIANT_KEY.match(key).groups()
        ref = f"{batch_name}/{asset_id}"
        try:
            if action == "approve":
                files = project.asset_files(key, verdict)
                missing = [f for f in files if f not in project.manifest.assets]
                if not files or missing:
                    errors.append(f"{key}: keep: " + (f"not in the manifest: {', '.join(missing)}" if missing
                                                      else "no files to approve"))
                    continue
                for f in files:
                    if project.manifest.assets[f].get("status") != asset_manifest.APPROVED:
                        project.manifest.assets[f]["status"] = asset_manifest.APPROVED
                        manifest_changed = True
                print(f"{key}: {tag}: approves {', '.join(files)}")
                withdrawn = withdraw(project, key, pending)
                if withdrawn:
                    print(f"{key}: {tag}: {withdrawn}")
            elif action == "drop":
                files = project.asset_files(key, verdict)
                for f in files:
                    if project.manifest.assets.pop(f, None) is not None:
                        manifest_changed = True
                    for path in (project.abs(f), project.abs(f) + ".import"):
                        if os.path.exists(path):
                            remove.append(path)
                print(f"{key}: {tag}: removes {', '.join(files) or 'nothing (no files)'}")
                materials.update({material: f"{key}: {tag}" for material in project.materials(files)})
                withdrawn = withdraw(project, key, pending)
                if withdrawn:
                    print(f"{key}: {tag}: {withdrawn}")
            else:
                reason = "reprompt" if action == "reprompt" else "reroll"
                message = requeue(project, ref, reason, key, verdict.get("note", "").strip(), pending)
                if action == "tally":
                    count = sum(1 for v in project.verdicts.values() if v["tag"] == tag)
                    message += f" ({tag}: {count} of {project.threshold} so far)"
                print(f"{key}: {tag}: {message}")
        except Error as e:
            errors.extend(e.errors)
            continue
        verdict["applied"] = project.today
    if errors:
        raise Error(project.reviews_path, errors)
    project.queue["requests"] = project.requests + pending
    errors = validate_queue(project.queue, project.config)
    if errors:
        raise Error(project.queue_path, errors)
    # Only now is every file that goes known: one of those doesn't count as a user.
    users = project.users(list(materials), set(remove)) if materials else {}
    for material, by in materials.items():
        if users[material]:
            print(f"{by}: keeps the material {material}, used by {', '.join(users[material])}; "
                  "check it, as the prop's textures go")
            continue
        print(f"{by}: removes the material {material}")
        if material in project.manifest.hand_made:
            project.manifest.hand_made.remove(material)
            manifest_changed = True
        if os.path.exists(project.abs(material)):
            remove.append(project.abs(material))
    if args.dry_run:
        print(f"dry run; {len(todo)} verdicts would be applied; nothing written")
        return 0
    for path in remove:
        os.remove(path)
        print(f"removed {path}")
    if manifest_changed:
        write(project.manifest_path, project.manifest.text())
    write(project.queue_path, project.queue_text())
    write(project.reviews_path, project.reviews_text())
    print(f"{len(todo)} verdicts applied")
    return 0


def tally(project):
    """{tally tag: [verdict keys]}, in the vocabulary's order."""
    counts = {name: [] for name, tag in project.tags.items() if tag["action"] == "tally"}
    for key in sorted(project.verdicts):
        tag = project.verdicts[key]["tag"]
        if tag in counts:
            counts[tag].append(key)
    return counts


def cmd_tally(project, args):
    counts = tally(project)
    print(f"cleanup tally across every batch (threshold {project.threshold}):")
    candidates = []
    for tag, keys in counts.items():
        line = f"  {tag}: {len(keys)}"
        if len(keys) >= project.threshold:
            issue = project.tags[tag].get("issue")
            if issue:
                line += f", at or over the threshold; filed as #{issue}"
            else:
                line += ", at or over the threshold: file a pipeline issue"
                candidates.append(tag)
        if keys:
            line += f" ({', '.join(keys)})"
        print(line)
    print(f"to file: {', '.join(candidates) if candidates else 'none'}")
    return 0


def cmd_session(project, args):
    name = args.name
    errors = []
    if not batches.ID_PATTERN.match(name) or len(name) > batches.MAX_ID or name == QUEUE_NAME:
        errors.append(f"\"{name}\" can't name a batch: lower-case letters, digits and _, starting with a "
                      f"letter, and not \"{QUEUE_NAME}\"")
    elif os.path.exists(project.batch_path(name)):
        errors.append(f"{project.batch_path(name)} already exists; name the session something else")
    if errors:
        raise Error(PROG, errors)
    waiting = project.waiting()
    unwritten = [r for r in waiting if r.get("needs_prompt")]
    if unwritten:
        print(f"{PROG}: refused: a reprompt still needs a new prompt ({len(unwritten)}): rewrite each one's "
              "\"prompt\" in the queue, then delete its \"needs_prompt\"", file=sys.stderr)
        for request in unwritten:
            print(f"  {describe(request)}; the owner's note: {request.get('review_note', '')}", file=sys.stderr)
        return 1
    if not waiting:
        print(f"{PROG}: refused: no requests are waiting; nothing to make", file=sys.stderr)
        return 1
    sources = sorted({r["source"] for r in waiting if ISSUE.match(r["source"])})
    reasons = {reason: sum(1 for r in waiting if r["reason"] == reason) for reason in REASONS}
    description = (f"Made from the request queue on {project.today} (tools/asset_pipeline/asset_queue.py session; "
                   "docs/ASSET_PIPELINE.md, \"Queue and triage\"): "
                   + ", ".join(f"{n} {reason}" for reason, n in reasons.items() if n)
                   + (f"; for {', '.join(sources)}" if sources else "") + ".")
    assets = [{key: value for key, value in r.items() if key in ENTRY_ORDER} for r in waiting]
    data = {"batch": name, "description": description, "assets": assets}
    errors = batches.validate(data, project.config, name, allow_retired=False)
    if errors:
        raise Error(project.batch_path(name), errors)
    for request in waiting:
        request["session"] = name
        print(f"takes {describe(request)}")
    batch = batches.Batch(project.batch_path(name), data, project.config)
    print(batches.summary(batch))
    if args.dry_run:
        print(f"dry run; would write {project.batch_path(name)}; nothing written")
        return 0
    write(project.batch_path(name), batch_text(name, description, assets))
    write(project.queue_path, project.queue_text())
    return 0


def cmd_list(project, args):
    waiting = project.waiting()
    taken = {}
    for request in project.requests:
        if "session" in request:
            taken.setdefault(request["session"], []).append(request)
    unwritten = [r for r in waiting if r.get("needs_prompt")]
    print(f"queue: {len(waiting) - len(unwritten)} ready, {len(unwritten)} need a new prompt, "
          f"{sum(len(r) for r in taken.values())} taken"
          + (f" ({', '.join(f'{s}: {len(r)}' for s, r in taken.items())})" if taken else ""))
    for request in waiting:
        state = "needs a new prompt" if request.get("needs_prompt") else "ready"
        note = f"; the owner's note: {request['review_note']}" if request.get("review_note") else ""
        print(f"  {state}: {describe(request)}{note}")
    if args.all:
        for session, requests in taken.items():
            for request in requests:
                print(f"  taken by {session}: {describe(request)}")
    unapplied = sum(1 for v in project.verdicts.values() if "applied" not in v)
    print(f"verdicts: {len(project.verdicts)}, {unapplied} not applied yet"
          + (" (run apply-reviews)" if unapplied else ""))
    return 0


# --- The estimate (#134) ------------------------------------------------------------


def figure(timings, name, kind=None):
    """The seconds per unit of step [name] (with [kind], the cleanup of that
    kind): (low, middle, high, where the figure comes from)."""
    key = CLEANUP_PREFIX + kind if kind else name
    recorded = [session["steps"][key] for session in timings["sessions"] if key in session["steps"]]
    recorded = [step["seconds"] / step["count"] for step in recorded][-timings["recent"]:]
    if recorded:
        middle = statistics.median(recorded)
        margin = timings["margin"]
        return (middle * (1 - margin), middle, middle * (1 + margin),
                f"recorded (median of {len(recorded)} session{'s' if len(recorded) > 1 else ''})")
    step = timings["steps"][name]
    low, high = step.get("by_kind", {}).get(kind, step["seconds"]) if kind else step["seconds"]
    return low, (low + high) / 2, high, "starting figure"


def triage_requests(project):
    """What apply-reviews would make of the verdicts not applied yet that
    queue something (reroll, reprompt and the tally tags' rerolls) or
    withdraw a waiting request (keep and drop, #148), worked out on a copy
    of the queue: (every request waiting after it, the requests it adds,
    the number of requests it withdraws, the problems that would stop it).
    Nothing changes."""
    shadow = copy.copy(project)
    shadow.queue = copy.deepcopy(project.queue)
    pending, errors, withdrawn = [], [], 0
    for key in sorted(project.verdicts):
        verdict = project.verdicts[key]
        tag = project.tags.get(verdict["tag"])
        if "applied" in verdict or tag is None:
            continue
        if tag["action"] in ("approve", "drop"):
            message = withdraw(shadow, key, pending)
            withdrawn += 1 if message and message.startswith("withdraws") else 0
            continue
        if tag["action"] not in REQUEUE_ACTIONS:
            continue
        batch_name, asset_id, _ = VARIANT_KEY.match(key).groups()
        reason = "reprompt" if tag["action"] == "reprompt" else "reroll"
        try:
            requeue(shadow, f"{batch_name}/{asset_id}", reason, key, verdict.get("note", "").strip(), pending)
        except Error as e:
            errors.extend(e.errors)
    return shadow.waiting() + pending, pending, withdrawn, errors


def estimate(project, archive, price=None, requests=None):
    """The estimate for the queue's ready requests (or for [requests], all
    counted as ready), as a dict (what estimate --json prints); with the
    queue's own, "triage": what the verdicts not applied yet would add."""
    timings, config = project.timings, project.config
    waiting = project.waiting() if requests is None else requests
    ready = [r for r in waiting if not r.get("needs_prompt")] if requests is None else list(requests)
    kept_low, kept_high = timings["kept_per_asset"]

    def kept(requests):
        return [sum(min(kept_low, r["variants"]) for r in requests),
                sum(min(kept_high, r["variants"]) for r in requests)]

    models = [r for r in ready if config.makes(r["kind"]) == "model"]
    textures = [r for r in ready if config.makes(r["kind"]) == "texture"]
    cut_outs = [r for r in textures if config.kinds[r["kind"]].get("finish") == "cut_out"]
    images = sum(r["variants"] for r in ready)
    session = 1 if ready else 0
    counts = {"session": [session, session], "image": [images, images], "model": kept(models),
              "texture": kept(textures), "cut_out": kept(cut_outs)}
    steps = []

    def add(name, step_name, count, kind=None):
        low, middle, high, source = figure(timings, step_name, kind)
        step = timings["steps"][step_name]
        steps.append({"step": name, "where": step["where"], "per": step["per"], "count": count,
                      "seconds_per_unit": [round(low, 1), round(middle, 1), round(high, 1)], "source": source,
                      "seconds": [round(low * count[0], 1), round(high * count[1], 1)]})

    for name in STEP_ORDER:
        if name == "setup":
            add(SETUP[archive], SETUP[archive], counts["session"])
        elif name == CLEANUP:
            for kind in sorted({r["kind"] for r in models}):
                add(CLEANUP_PREFIX + kind, CLEANUP, kept([r for r in models if r["kind"] == kind]), kind)
        else:
            add(name, name, counts[timings["steps"][name]["per"]])
    gpu = [sum(s["seconds"][i] for s in steps if s["where"] == "gpu") / 3600 for i in (0, 1)]
    laptop = [gpu[i] + sum(s["seconds"][i] for s in steps if s["where"] == "laptop") / 3600 for i in (0, 1)]
    prices = [price, price] if price is not None else timings["gpu_usd_per_hour"]
    storage = timings["storage_usd"] if ready else [0, 0]
    cost = [gpu[i] * prices[i] + storage[i] for i in (0, 1)]
    result = {
        "empty": not ready, "ready": len(ready), "need_prompt": len(waiting) - len(ready),
        "extensions_archive": archive,
        "laptop_hours": [round(h, 2) for h in laptop], "gpu_hours": [round(h, 2) for h in gpu],
        "cost_usd": [round(c, 2) for c in cost], "gpu_usd_per_hour": prices, "storage_usd": storage,
        "counts": {"assets": len(ready), "images": images, "models": counts["model"],
                   "textures": counts["texture"], "cut_outs": counts["cut_out"],
                   "model_kinds": sorted({r["kind"] for r in models}),
                   "no_3d_kinds": sorted({r["kind"] for r in textures})},
        "steps": steps,
    }
    if requests is None:
        after, added, withdrawn, errors = triage_requests(project)
        verdicts = [v for v in project.verdicts.values() if "applied" not in v]
        then = estimate(project, archive, price, after)
        result["triage"] = {
            "verdicts": len(verdicts),
            "rerolls": sum(1 for r in added if r["reason"] == "reroll"),
            "reprompts": sum(1 for r in added if r["reason"] == "reprompt"),
            "withdrawals": withdrawn,
            "errors": errors,
            "then": {key: then[key] for key in ("ready", "laptop_hours", "gpu_hours", "cost_usd", "counts")},
        }
    return result


def span(values, unit=""):
    text = [f"${v:.2f}" if unit == "$" else f"{v:g}" for v in values]
    return text[0] if text[0] == text[1] else f"{text[0]}-{text[1]}"


def duration(seconds):
    low, high = seconds
    if high < 90 * 60:
        return span([round(low / 60, 1), round(high / 60, 1)]) + " min"
    return span([round(low / 3600, 2), round(high / 3600, 2)]) + " h"


def cmd_estimate(project, args):
    if args.price is not None and args.price < 0:
        raise Error(PROG, [f"--price {args.price}: a price can't be below 0"])
    result = estimate(project, args.extensions_archive, args.price)
    if args.json:
        print(json.dumps(result, indent=1))
        return 0
    if result["empty"]:
        print("estimate: the queue has no ready requests; nothing to run, so 0 h with the laptop on, 0 GPU hours, "
              "$0" + (f" ({result['need_prompt']} reprompts still need a new prompt)" if result["need_prompt"] else ""))
        print_triage(result["triage"])
        return 0
    counts = result["counts"]
    print(f"estimate for the queue's {result['ready']} ready requests"
          + (f" ({result['need_prompt']} need a new prompt and are not counted)" if result["need_prompt"] else "")
          + ", setup " + ("with" if result["extensions_archive"] else "without") + " the extensions archive:")
    print(f"  the laptop stays on: {span(result['laptop_hours'])} h (the GPU session, then the local steps)")
    print(f"  GPU hours: {span(result['gpu_hours'])} h")
    print(f"  cost: {span(result['cost_usd'], '$')} (GPU {span(result['gpu_usd_per_hour'], '$')} an hour, "
          f"storage {span(result['storage_usd'], '$')})")
    print(f"  counts: {counts['assets']} assets, {counts['images']} images; models {span(counts['models'])}"
          + (f" ({', '.join(counts['model_kinds'])})" if counts["model_kinds"] else "")
          + f"; textures {span(counts['textures'])}"
          + (f" ({', '.join(counts['no_3d_kinds'])}: no 3D step)" if counts["no_3d_kinds"] else ""))
    print("  per step:")
    for step in result["steps"]:
        low, _, high = step["seconds_per_unit"]
        print(f"    {step['step']:<16} {step['where']:<6} {span(step['count'])} x {span([low, high])} s "
              f"per {step['per'].replace('_', '-')} = {duration(step['seconds'])}; {step['source']}")
    print_triage(result["triage"])
    return 0


def print_triage(triage):
    """The estimate's line for the verdicts not applied yet, if any."""
    if not triage["verdicts"]:
        return
    then = triage["then"]
    print(f"  verdicts not applied yet: {triage['verdicts']}, adding rerolls: {triage['rerolls']}, reprompts: "
          f"{triage['reprompts']}"
          + (f", withdrawing {triage['withdrawals']} waiting" if triage["withdrawals"] else "")
          + f"; after apply-reviews, with every waiting request's prompt ready, "
          f"{then['ready']} requests: the laptop stays on {span(then['laptop_hours'])} h, GPU hours "
          f"{span(then['gpu_hours'])} h, cost {span(then['cost_usd'], '$')}")
    for error in triage["errors"]:
        print(f"  apply-reviews would stop: {error}")


def parse_duration(text, where):
    match = DURATION.match(text.strip())
    if not match:
        raise Error(PROG, [f"{where}: \"{text}\" is not a time: seconds, or a number with s, m or h"])
    return float(match.group(1)) * {None: 1, "s": 1, "m": 60, "min": 60, "h": 3600}[match.group(2)]


def read_progress(path, prog):
    """{"seconds", "count"} from the log of [prog]: how many progress lines
    (images, models) it has, and the sum of each run's last seconds. A log
    can hold several runs (the runbook reruns a script to retry what failed,
    appending to the same log), and each run's clock starts at 0; a run
    starts at the script's "N to make" / "N to turn into models" line, or
    where the [i/n] counter falls back."""
    if not os.path.exists(path):
        raise Error(path, ["no such log"])
    total, count, run_seconds, last_i = 0, 0, 0, 0
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            match = PROGRESS[prog].search(line)
            if match:
                i = int(match.group(1))
                if i <= last_i:
                    total, run_seconds = total + run_seconds, 0
                count, last_i = count + 1, i
                run_seconds = max(run_seconds, int(match.group(3)))
            elif RUN_START[prog].search(line):
                total, run_seconds, last_i = total + run_seconds, 0, 0
    if not count:
        raise Error(path, [f"no progress lines of {prog} (\"{prog}: [i/n] … N s)\")"])
    return {"seconds": total + run_seconds, "count": count}


def read_cleanup(path, batch):
    """{"cleanup:<kind>": {"seconds", "count"}} from a cleanup report, the
    models' kinds from [batch]."""
    data = batches.read_json(path)
    if not isinstance(data, dict) or not data:
        raise Error(path, ["a cleanup report is an object, one model per key"])
    steps, errors = {}, []
    for stem, result in sorted(data.items()):
        image = batch.image(stem)
        if image is None:
            errors.append(f"\"{stem}\" is not an image of batch {batch.name}")
            continue
        seconds = result.get("seconds") if isinstance(result, dict) else None
        if not is_number(seconds):
            errors.append(f"\"{stem}\" has no \"seconds\" (a report from before #134?)")
            continue
        step = steps.setdefault(CLEANUP_PREFIX + image["asset"]["kind"], {"seconds": 0, "count": 0})
        step["seconds"] = round(step["seconds"] + seconds, 1)
        step["count"] += 1
    if errors:
        raise Error(path, errors)
    return steps


def cmd_record_session(project, args):
    name, timings = args.name, project.timings
    path = project.batch_path(name)
    if not batches.ID_PATTERN.match(name) or name == QUEUE_NAME or not os.path.exists(path):
        raise Error(PROG, [f"\"{name}\" must be the session's batch, {path}"])
    batch = batches.load(path, project.config)
    steps = {}
    if args.images_log:
        steps["images"] = read_progress(args.images_log, "generate_images.py")
    if args.models_log:
        steps["image_to_3d"] = read_progress(args.models_log, "images_to_3d.py")
        # Its times count each model's compression in.
        steps["draco"] = {"seconds": 0, "count": steps["image_to_3d"]["count"]}
    if args.cleanup_report:
        steps.update(read_cleanup(args.cleanup_report, batch))
    errors = []
    for text in args.step:
        step, _, value = text.partition("=")
        step = SETUP[args.extensions_archive] if step == "setup" else step
        time_text, _, count_text = value.partition("/")
        problems = step_name_errors(step, timings["steps"], project.config.kinds)
        if not value or problems:
            errors.extend(f"--step {text}: {p}" for p in problems or ["it is STEP=TIME[/COUNT]"])
            continue
        per = timings["steps"][CLEANUP if step.startswith(CLEANUP_PREFIX) else step]["per"]
        if not count_text and per != "session":
            errors.append(f"--step {text}: {step} is timed per {per}: give the count, STEP=TIME/COUNT")
            continue
        try:
            seconds = parse_duration(time_text, f"--step {text}")
        except Error as e:
            errors.extend(e.errors)
            continue
        if count_text and (not count_text.isdigit() or int(count_text) < 1):
            errors.append(f"--step {text}: the count must be a whole number from 1")
            continue
        steps[step] = {"seconds": round(seconds, 1), "count": int(count_text) if count_text else 1}
    if errors:
        raise Error(PROG, errors)
    if not steps:
        raise Error(PROG, ["nothing to record: give the logs, the cleanup report or --step"])
    session = {"date": args.date or project.today, "gpu": args.gpu, "batch": name,
               "extensions_archive": args.extensions_archive, "steps": steps}
    errors = validate_session(session, timings["steps"], project.config.kinds)
    if errors:
        raise Error(PROG, errors)
    timings["sessions"].append(session)
    for step, value in steps.items():
        print(f"records {step}: {value['seconds']:g} s for {value['count']} "
              f"({value['seconds'] / value['count']:.1f} s each)")
    if args.dry_run:
        print(f"dry run; would append the session to {project.timings_path}; nothing written")
        return 0
    write(project.timings_path, timings_text(timings))
    return 0


def timings_text(timings):
    lines = []
    for key in TIMINGS_KEYS:
        if key == "steps":
            body = ",\n".join(f"\t\t{dump(name)}: {dump(step)}" for name, step in timings["steps"].items())
            lines.append(f"\t\"steps\": {{\n{body}\n\t}}")
        elif key == "sessions":
            body = ",\n".join(f"\t\t{dump(ordered(s, SESSION_KEYS))}" for s in timings["sessions"])
            lines.append("\t\"sessions\": " + (f"[\n{body}\n\t]" if body else "[]"))
        elif key in timings:
            lines.append(f"\t{dump(key)}: {dump(timings[key])}")
    return "{\n" + ",\n".join(lines) + "\n}\n"


def parse_args(argv=None):
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--root", default=batches.REPO,
                        help="the project whose queue, verdicts, manifest and batches to use (default: this repo)")
    common.add_argument("--tags", default=TAGS_PATH, help="the triage vocabulary (default: %(default)s)")
    common.add_argument("--timings", default=TIMINGS_PATH, help="the figures estimate uses, and record-session "
                        "appends to (default: %(default)s)")
    common.add_argument("--dry-run", action="store_true", help="print what it would do; write nothing")
    p = argparse.ArgumentParser(prog=PROG, description=__doc__.split("\n\n")[0])
    sub = p.add_subparsers(dest="command", required=True)

    add = sub.add_parser("add", parents=[common], help="append requests to the queue, from a batch-format file "
                         "or from flags")
    add.add_argument("file", nargs="?", help="a batch-format file whose assets to queue; an entry may carry "
                     "reason, source and replaces")
    add.add_argument("--source", help="\"#N\": the issue that asks for them")
    add.add_argument("--reason", choices=REASONS, help="default: new; with --replaces, reroll, or reprompt "
                     "when --prompt is given")
    add.add_argument("--replaces", metavar="BATCH/ID", help="the asset a reroll or reprompt makes again: it "
                     "queues that asset's entry with a new seed, and the entry flags given (all but --id) replace "
                     "its keys; with --prompt the reason defaults to reprompt, which is then ready at once")
    add.add_argument("--review-note", dest="review_note", help="with --replaces: why it is made again (the "
                     "request's review_note)")
    for flag in ("id", "kind", "prompt", "style", "framing", "note"):
        add.add_argument(f"--{flag}")
    add.add_argument("--variants", type=int)
    add.add_argument("--seed", type=int, help="default: past every seed used so far for the id")
    add.add_argument("--size-m", dest="size_m", type=float)
    add.add_argument("--triangles", type=int)

    sub.add_parser("apply-reviews", parents=[common], help="carry out every verdict not applied yet")
    sub.add_parser("tally", parents=[common], help="count each cleanup: tag across every batch; list those at "
                   "or over the threshold")
    session = sub.add_parser("session", parents=[common], help="turn the waiting requests into the batch "
                             "asset_batches/NAME.json, and mark them taken")
    session.add_argument("name")
    listing = sub.add_parser("list", parents=[common], help="what is in the queue, and its state")
    listing.add_argument("--all", action="store_true", help="also list the requests sessions took")

    est = sub.add_parser("estimate", parents=[common], help="how long the laptop must stay on, the GPU hours and "
                         "the cost of running the queue's ready requests (timings.json); and the same after the "
                         "verdicts not applied yet")
    est.add_argument("--extensions-archive", action="store_true",
                     help="the setup unpacks the extensions archive instead of compiling them")
    est.add_argument("--price", type=float, metavar="USD_PER_HOUR",
                     help="the GPU's price an hour, in place of timings.json's range")
    est.add_argument("--json", action="store_true", help="print the estimate as JSON")
    record = sub.add_parser("record-session", parents=[common], help="append a finished session's step times to "
                            "timings.json, from its logs, its cleanup report and --step")
    record.add_argument("name", help="the session's batch, asset_batches/NAME.json")
    record.add_argument("--gpu", required=True, help="the GPU it ran on, e.g. \"RTX 4090\"")
    record.add_argument("--date", help="the session's date, YYYY-MM-DD (default: today)")
    record.add_argument("--extensions-archive", action="store_true",
                        help="the setup used the extensions archive (--step setup=… is then setup_archive)")
    record.add_argument("--images-log", metavar="FILE", help="generate_images.py's output")
    record.add_argument("--models-log", metavar="FILE", help="images_to_3d.py's output (its times include the "
                        "Draco compression)")
    record.add_argument("--cleanup-report", metavar="FILE", help="cleanup_generated.py's --report")
    record.add_argument("--step", action="append", default=[], metavar="STEP=TIME[/COUNT]",
                        help="a step's total time (seconds, or with s, m or h) and, unless it is per session, "
                        "how many units it took: e.g. setup=40m, culling=12m/96, fetch=4m, cleanup:prop=6m/8")
    return p.parse_args(argv)


COMMANDS = {"add": cmd_add, "apply-reviews": cmd_apply_reviews, "tally": cmd_tally, "session": cmd_session,
            "list": cmd_list, "estimate": cmd_estimate, "record-session": cmd_record_session}


def main(argv=None):
    args = parse_args(argv)
    try:
        project = Project(args.root, args.tags, args.timings)
        return COMMANDS[args.command](project, args)
    except Error as e:
        lines = [f"{PROG}: {e.path}: {error}" for error in e.errors]
        lines.append(f"{PROG}: nothing was done")
        print("\n".join(lines), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""The asset request queue and the triage verdicts that feed it
(docs/ASSET_PIPELINE.md, "Queue and triage"; docs/DESIGN.md, "Queue and
triage", #132, #133).

    python3 tools/asset_pipeline/asset_queue.py add [FILE] --source '#N' [flags] [--dry-run]
    python3 tools/asset_pipeline/asset_queue.py apply-reviews [--dry-run]
    python3 tools/asset_pipeline/asset_queue.py tally
    python3 tools/asset_pipeline/asset_queue.py session NAME [--dry-run]
    python3 tools/asset_pipeline/asset_queue.py list [--all]

Three files, each validated by every command before it does anything:

- asset_batches/queue.json, the queue: {"_comment": "…", "requests": [...]}.
  A request is an asset entry in the batch format (batch.py) plus:
  "reason" (new, reroll or reprompt); "source" ("#N", the issue, or
  "<batch>/<id>_<n>", the verdict it came from); "replaces" ("<batch>/<id>",
  the asset a reroll or reprompt makes again; only for those); "review_note"
  (the owner's note, optional); "needs_prompt" (true: a reprompt whose
  prompt Claude has not rewritten yet; only for a reprompt); "session" (the
  batch that took it; absent while it waits). An id is used once among the
  waiting requests, and once in each session.
- tools/asset_pipeline/review_tags.json, the triage vocabulary: each tag's
  action (approve, reroll, reprompt, tally, drop), whether it needs a
  note, and the tally threshold.
- tools/asset_reviews.json, the verdicts: {"_comment": "…", "verdicts":
  {"<batch>/<id>_<n>": {"tag", "note", "in_source_image", "date", "files",
  "applied", "previous"}}}. "files" are the asset's cleaned files (res://
  paths); "applied" is the date apply-reviews carried the verdict out
  (absent until then); "previous" lists the verdicts this one replaced,
  oldest first.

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
import sys

PIPELINE_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, PIPELINE_DIR)
import batch as batches  # noqa: E402

sys.path.insert(0, os.path.join(batches.REPO, "tools", "blender"))
import asset_manifest  # noqa: E402

PROG = "asset_queue.py"
TAGS_PATH = os.path.join(PIPELINE_DIR, "review_tags.json")
# Where the files are, under --root.
QUEUE = os.path.join("asset_batches", "queue.json")
REVIEWS = os.path.join("tools", "asset_reviews.json")
MANIFEST = os.path.join("tools", "asset_manifest.json")
BATCHES = "asset_batches"
QUEUE_NAME = "queue"

REASONS = ("new", "reroll", "reprompt")
ACTIONS = ("approve", "reroll", "reprompt", "tally", "drop")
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
    entry = {key: value for key, value in request.items() if key not in QUEUE_KEYS}
    errors = [f"not a valid batch entry: {error}" for error in batches.validate_asset(entry, config)]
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


# --- The files --------------------------------------------------------------------


class Project:
    """The queue, the verdicts, the vocabulary and the asset manifest of the
    project at [root], validated."""

    def __init__(self, root, tags_path=TAGS_PATH):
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


def requeue(project, ref, reason, source, note, pending):
    """Queues the asset [ref] ("<batch>/<id>") again, for [reason] (reroll
    or reprompt), with a new seed; [pending] are the requests this run
    adds. Returns the message to print. An asset already waiting is not
    queued twice: a reprompt upgrades a waiting reroll of it."""
    batch_name, asset_id = ASSET_REF.match(ref).groups()
    waiting = [r for r in project.waiting() + pending if r["id"] == asset_id]
    if waiting:
        request = waiting[0]
        if request.get("replaces") != ref:
            raise Error(project.queue_path, [f"can't queue {ref} again: a request for another asset with the id "
                                             f"\"{asset_id}\" is waiting ({describe(request)})"])
        if note:
            request["review_note"] = "; ".join(filter(None, [request.get("review_note", ""), note]))
        if reason == "reprompt" and request["reason"] != "reprompt":
            request["reason"] = "reprompt"
            request["needs_prompt"] = True
            return f"already queued; now a reprompt: {describe(request)}"
        return f"already queued: {describe(request)}"
    entry = project.entry(batch_name, asset_id)
    entry["seed"] = project.next_seed(asset_id, pending)
    request = {**entry, "reason": reason, "source": source, "replaces": ref}
    if note:
        request["review_note"] = note
    if reason == "reprompt":
        request["needs_prompt"] = True
    errors = validate_request(request, project.config)
    if errors:
        raise Error(project.queue_path, [f"{ref}: {error}" for error in errors])
    pending.append(request)
    return f"queued {describe(request)}"


def cmd_add(project, args):
    pending = []
    if args.file:
        data = batches.read_json(args.file)
        if not isinstance(data, dict) or not isinstance(data.get("assets"), list) or not data["assets"]:
            raise Error(args.file, ["must be a batch: an object with a non-empty \"assets\" list"])
        entries = data["assets"]
    elif args.replaces and args.prompt is None:
        if not ASSET_REF.match(args.replaces):
            raise Error(PROG, [f"--replaces {args.replaces}: it must be \"<batch>/<id>\""])
        if not args.source:
            raise Error(PROG, ["--source is required"])
        reason = args.reason or "reroll"
        if reason == "new":
            raise Error(PROG, ["--replaces is only for a reroll or a reprompt"])
        print(requeue(project, args.replaces, reason, args.source, args.note, pending))
        return finish_add(project, args, pending)
    else:
        flags = {"id": args.id, "kind": args.kind, "prompt": args.prompt, "style": args.style,
                 "framing": args.framing, "variants": args.variants, "seed": args.seed, "size_m": args.size_m,
                 "triangles": args.triangles, "note": args.note, "replaces": args.replaces}
        entries = [{key: value for key, value in flags.items() if value is not None}]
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
            elif action == "drop":
                files = project.asset_files(key, verdict)
                for f in files:
                    if project.manifest.assets.pop(f, None) is not None:
                        manifest_changed = True
                    for path in (project.abs(f), project.abs(f) + ".import"):
                        if os.path.exists(path):
                            remove.append(path)
                print(f"{key}: {tag}: removes {', '.join(files) or 'nothing (no files)'}")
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
    errors = batches.validate(data, project.config, name)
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


def parse_args(argv=None):
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--root", default=batches.REPO,
                        help="the project whose queue, verdicts, manifest and batches to use (default: this repo)")
    common.add_argument("--tags", default=TAGS_PATH, help="the triage vocabulary (default: %(default)s)")
    common.add_argument("--dry-run", action="store_true", help="print what it would do; write nothing")
    p = argparse.ArgumentParser(prog=PROG, description=__doc__.split("\n\n")[0])
    sub = p.add_subparsers(dest="command", required=True)

    add = sub.add_parser("add", parents=[common], help="append requests to the queue, from a batch-format file "
                         "or from flags")
    add.add_argument("file", nargs="?", help="a batch-format file whose assets to queue; an entry may carry "
                     "reason, source and replaces")
    add.add_argument("--source", help="\"#N\": the issue that asks for them")
    add.add_argument("--reason", choices=REASONS, help="default: new (reroll with --replaces alone)")
    add.add_argument("--replaces", metavar="BATCH/ID", help="the asset a reroll or reprompt makes again; alone, "
                     "it queues that asset's entry with a new seed")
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
    return p.parse_args(argv)


COMMANDS = {"add": cmd_add, "apply-reviews": cmd_apply_reviews, "tally": cmd_tally, "session": cmd_session,
            "list": cmd_list}


def main(argv=None):
    args = parse_args(argv)
    try:
        project = Project(args.root, args.tags)
        return COMMANDS[args.command](project, args)
    except Error as e:
        lines = [f"{PROG}: {e.path}: {error}" for error in e.errors]
        lines.append(f"{PROG}: nothing was done")
        print("\n".join(lines), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())

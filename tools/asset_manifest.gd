extends RefCounted
## The asset manifest, tools/asset_manifest.json (docs/DESIGN.md, "Asset
## lifecycle"), and the rules every asset tool shares: which assets a run
## builds, and that an approved asset is not overwritten without --force.
## tools/blender/asset_manifest.py is the same for the Blender scripts.
##
## A tool owns assets, each with an id and the files it writes (as
## res:// paths). A run's user arguments (after "--") name what it builds:
##
## - [code]--only ID[/code] (or [code]--only=ID[/code], repeatable): build
##   these assets.
## - [code]--all[/code]: build every asset the tool owns.
## - neither: build only the assets with a file that is missing, not in the
##   manifest, or [code]draft[/code], and say which.
## - [code]--force[/code]: allow overwriting an [code]approved[/code] file.
##   Without it, a run that would overwrite one writes nothing, names the
##   asset and fails.
##
## After a run, [method record] lists each file it wrote that the manifest
## doesn't know yet, as [code]draft[/code], with any details the tool gives
## (cleanup_generated.py's provenance: [code]batch[/code], [code]id[/code],
## [code]variant[/code], [code]image_sha256[/code]). A build tool never
## changes a status: approving is an edit to the manifest, or, for an AI
## pipeline asset, the owner's keep, which
## tools/asset_pipeline/asset_queue.py apply-reviews carries out.

const PATH := "res://tools/asset_manifest.json"
const DRAFT := "draft"
const APPROVED := "approved"
const ONLY_ARG := "--only"
const ALL_ARG := "--all"
const FORCE_ARG := "--force"
## The order of an entry's keys when the manifest is written; any other key
## follows, sorted.
const ENTRY_KEYS: Array[String] = ["tool", "status", "note"]

## Where this manifest is read from and written to.
var path := PATH
var comment := ""
## Each generated file (res:// path) to its entry: {"tool", "status",
## optional "note"}.
var assets := {}
## The hand-written files in the generated-asset directories.
var hand_made: Array = []


## The manifest at [param manifest_path]; empty (with an error) when it
## can't be read.
static func open(manifest_path := PATH) -> RefCounted:
	var manifest := new()
	manifest.path = manifest_path
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not parsed is Dictionary:
		push_error("could not read the asset manifest %s" % manifest_path)
		return manifest
	manifest.comment = parsed.get("_comment", "")
	manifest.assets = parsed.get("assets", {})
	manifest.hand_made = parsed.get("hand_made", [])
	return manifest


## [param file]'s status: [constant APPROVED], [constant DRAFT], or "" when
## the manifest doesn't list it.
func status(file: String) -> String:
	var entry: Variant = assets.get(file)
	return entry.get("status", "") if entry is Dictionary else ""


## The files of [param files] that are approved.
func approved_in(files: Array) -> Array[String]:
	var out: Array[String] = []
	for file: String in files:
		if status(file) == APPROVED:
			out.append(file)
	return out


## Whether an asset with [param files] is still to be built: one of them is
## missing, not in the manifest, or a draft.
func needs_build(files: Array) -> bool:
	for file: String in files:
		if not FileAccess.file_exists(file) or status(file) != APPROVED:
			return true
	return false


## The user arguments [param args] as {"targets": the ids named, "all",
## "force", "errors": the arguments not understood}.
static func parse_args(args: PackedStringArray) -> Dictionary:
	var parsed := {"targets": [], "all": false, "force": false, "errors": []}
	var i := 0
	while i < args.size():
		var arg := args[i]
		if arg == ONLY_ARG and i + 1 < args.size():
			parsed.targets.append(args[i + 1])
			i += 1
		elif arg.begins_with(ONLY_ARG + "="):
			parsed.targets.append(arg.trim_prefix(ONLY_ARG + "="))
		elif arg == ALL_ARG:
			parsed.all = true
		elif arg == FORCE_ARG:
			parsed.force = true
		else:
			parsed.errors.append(arg)
		i += 1
	return parsed


## Which of [param owned] (each asset id the tool owns to the files it
## writes) a run builds: [param targets] if any are named, every asset with
## [param all], else those [method needs_build] picks. Returns {"build":
## the ids to build, in [param owned]'s order; "refused": the ids that would
## overwrite an approved file without [param force]; "unknown": targets the
## tool doesn't own}. The run may go ahead only when the last two are empty.
func plan(owned: Dictionary, targets: Array, all: bool, force: bool) -> Dictionary:
	var result := {"build": [], "refused": [], "unknown": []}
	for target: String in targets:
		if not owned.has(target):
			result.unknown.append(target)
	for id: String in owned:
		var named: bool = all or id in targets
		if not named and (not targets.is_empty() or not needs_build(owned[id])):
			continue
		if not force and not approved_in(owned[id]).is_empty():
			result.refused.append(id)
		else:
			result.build.append(id)
	return result


## Runs [method plan] for the tool [param tool_name] on [param args] (see
## [method parse_args]) and prints what it builds; prints the reasons and
## returns null when the run must stop, else the ids to build (perhaps
## none).
func select(tool_name: String, owned: Dictionary, args: PackedStringArray) -> Variant:
	var parsed := parse_args(args)
	if not parsed.errors.is_empty():
		printerr("%s: unknown arguments %s (expected --only ID, --all, --force)" % [tool_name, " ".join(parsed.errors)])
		return null
	var result := plan(owned, parsed.targets, parsed.all, parsed.force)
	var ok := true
	for id: String in result.unknown:
		printerr("%s: no asset \"%s\" (expected one of %s)" % [tool_name, id, ", ".join(owned.keys())])
		ok = false
	for id: String in result.refused:
		var approved := approved_in(owned[id])
		var what := "is approved" if approved.size() == owned[id].size() \
				else "has approved files (%s)" % ", ".join(approved)
		printerr("%s: %s %s; not overwriting it without --force" % [tool_name, id, what])
		ok = false
	if not ok:
		return null
	if result.build.is_empty():
		print("%s: nothing to build (every asset is approved; name one with --only ID, and add --force to rebuild an approved one)" % tool_name)
	elif parsed.targets.is_empty() and not parsed.all:
		print("%s: building the missing or draft assets: %s" % [tool_name, ", ".join(result.build)])
	return result.build


## Lists each of [param files] (written by [param tool], a res:// path)
## that the manifest doesn't know as a draft, sets [param details] (other
## keys) on each of their entries, and writes the manifest if that changed
## it. A status is never changed.
func record(files: Array, tool: String, details := {}) -> Error:
	var changed := false
	for file: String in files:
		if file in hand_made:
			continue
		if not assets.has(file):
			assets[file] = {"tool": tool, "status": DRAFT}
			changed = true
		for key: String in details:
			if not key in ENTRY_KEYS and assets[file].get(key) != details[key]:
				assets[file][key] = details[key]
				changed = true
	return save() if changed else OK


## The manifest as it is written: one entry per line, sorted by path.
func to_text() -> String:
	var lines: Array[String] = []
	var files: Array = assets.keys()
	files.sort()
	for file: String in files:
		lines.append("\t\t%s: %s" % [JSON.stringify(file), _entry_text(assets[file])])
	var made: Array[String] = []
	for file: String in hand_made:
		made.append("\t\t" + JSON.stringify(file))
	made.sort()
	return "{\n\t\"_comment\": %s,\n\t\"assets\": {\n%s\n\t},\n\t\"hand_made\": [\n%s\n\t]\n}\n" % [
		JSON.stringify(comment), ",\n".join(lines), ",\n".join(made)]


func save() -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("could not write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return FileAccess.get_open_error()
	file.store_string(to_text())
	file.close()
	print("updated ", path)
	return OK


func _entry_text(entry: Dictionary) -> String:
	var keys: Array = entry.keys()
	keys.sort()
	var ordered: Array = []
	for key: String in ENTRY_KEYS:
		if entry.has(key):
			ordered.append(key)
	for key: String in keys:
		if not key in ordered:
			ordered.append(key)
	var parts: Array[String] = []
	for key: String in ordered:
		parts.append("%s: %s" % [JSON.stringify(key), _value_text(entry[key])])
	return "{" + ", ".join(parts) + "}"


## [param value] as the Python twin writes it: JSON reads every number as a
## float, so a whole number (a provenance's variant) is written as one.
static func _value_text(value: Variant) -> String:
	if value is float and is_finite(value) and value == floorf(value) and absf(value) < 9.0e15:
		return str(int(value))
	return JSON.stringify(value)

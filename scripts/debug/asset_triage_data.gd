class_name AssetTriageData
extends RefCounted
## The data behind the triage app (scenes/debug/asset_triage.tscn, #135;
## docs/ASSET_PIPELINE.md, "Queue and triage"): which cleaned models wait
## for the owner's verdict, what the cleanup's report says of each, its
## source image, the triage vocabulary, writing a verdict, and the queue's
## estimate.
##
## It reads tools/asset_manifest.json, tools/asset_reviews.json (under
## [member root]) and the vocabulary ([member tags_path]), and writes only
## the verdicts, each at once. It never writes the queue or a batch file:
## Godot's JSON would write their integers as floats (2.0), which their
## validation rejects. Applying the verdicts stays
## tools/asset_pipeline/asset_queue.py apply-reviews, which Claude runs.
## Every path is absolute, so the tests point it at scratch copies.

## The tools that write the models to triage (their manifest entries' tool):
## the cleanup, and the one that builds a kept prop again in more detail (#334).
const CLEANUP_TOOL := "res://tools/blender/cleanup_generated.py"
const DETAILED_TOOL := "res://tools/blender/build_detailed_props.py"
## The report the cleanup keeps beside a batch's cleaned models.
const REPORT_NAME := "cleanup_report.json"
const MANIFEST := "tools/asset_manifest.json"
const REVIEWS := "tools/asset_reviews.json"
## The action of the tag that approves a model.
const APPROVE := "approve"
## A tally tag's action, and its name's prefix (cleanup:<defect>).
const TALLY := "tally"
const TALLY_PREFIX := "cleanup:"
## A verdict's keys, in the order asset_queue.py writes them.
const VERDICT_KEYS: Array[String] = ["tag", "note", "in_source_image", "date", "files", "applied", "previous"]

## The project the files and res:// paths are in (asset_queue.py --root).
var root := ""
## The triage vocabulary (asset_queue.py --tags).
var tags_path := ""
## The figures the estimate uses (asset_queue.py --timings).
var timings_path := ""
## tools/asset_pipeline/asset_queue.py.
var queue_script := ""
## Where the source images are: <asset_data>/<batch>/<id>_<n>.png.
var asset_data := ""
## The Python that runs [member queue_script].
var python := "python3"

## The vocabulary's tags, in its order: name -> {action, note_required,
## description, issue}.
var tags := {}
## The verdicts: "<batch>/<id>_<n>" -> verdict.
var verdicts := {}
## The reviews file's _comment, kept as it is.
var _comment := ""
## Every generated model of the manifest, draft or not, by key: {key, batch,
## stem, glb (absolute), files (res://), draft, approved, detailed}.
var _models := {}


## The data of the project at [param project_root] (default: this one),
## with its vocabulary, figures and asset_queue.py, and the source images
## in $RPG_ASSET_DATA (else <root>/asset_runs). Call [method reload] next.
func _init(project_root := "") -> void:
	root = project_root if project_root != "" else ProjectSettings.globalize_path("res://")
	tags_path = ProjectSettings.globalize_path("res://tools/asset_pipeline/review_tags.json")
	timings_path = ProjectSettings.globalize_path("res://tools/asset_pipeline/timings.json")
	queue_script = ProjectSettings.globalize_path("res://tools/asset_pipeline/asset_queue.py")
	var data := OS.get_environment("RPG_ASSET_DATA")
	asset_data = data if data != "" else root.path_join("asset_runs")


## Reads the vocabulary, the verdicts and the manifest again. Returns ""
## or what is wrong with them.
func reload() -> String:
	var vocabulary: Variant = _read_json(tags_path)
	if not vocabulary is Dictionary or not vocabulary.get("tags") is Dictionary:
		return "can't read the vocabulary %s" % tags_path
	tags = vocabulary.tags
	var reviews: Variant = _read_json(_path(REVIEWS))
	if not reviews is Dictionary or not reviews.get("verdicts") is Dictionary:
		return "can't read the verdicts %s" % _path(REVIEWS)
	verdicts = reviews.verdicts
	_comment = str(reviews.get("_comment", ""))
	var manifest: Variant = _read_json(_path(MANIFEST))
	if not manifest is Dictionary or not manifest.get("assets") is Dictionary:
		return "can't read the manifest %s" % _path(MANIFEST)
	_models = _cleaned_models(manifest.assets)
	return ""


## The models to triage, by key, sorted: every generated model whose files
## are all draft and that has no verdict, or was rebuilt since (see
## [method was_rebuilt]); with [param with_triaged] also the others that
## have one, and with [param with_approved] the approved ones, which take no
## verdict (#353).
func models(with_triaged := false, with_approved := false) -> Array[String]:
	var keys: Array[String] = []
	for key: String in _models:
		var waits: bool = _models[key].draft and (with_triaged or not verdicts.has(key) or was_rebuilt(key))
		if waits or (with_approved and _models[key].approved):
			keys.append(key)
	keys.sort()
	return keys


## Whether model [param key] was kept, and that approved it, but it is a
## draft again: it was built again since, and waits for a new verdict.
func was_rebuilt(key: String) -> bool:
	var verdict: Dictionary = verdicts.get(key, {})
	return (_models.has(key) and _models[key].draft and verdict.has("applied")
		and tags.get(verdict.get("tag"), {}).get("action") == APPROVE)


## The model [param key]: {key, batch, stem, glb (its absolute path), files
## (its res:// files), draft and approved (whether all its files are),
## detailed (built by [constant DETAILED_TOOL])}; empty when there is none.
func model(key: String) -> Dictionary:
	return _models.get(key, {})


## The tag names, in the vocabulary's order.
func tag_names() -> Array[String]:
	var names: Array[String] = []
	for name: String in tags:
		names.append(name)
	return names


## The tally tags (cleanup:<defect>), in the vocabulary's order.
func tally_tags() -> Array[String]:
	var names: Array[String] = []
	for name in tag_names():
		if is_tally(name):
			names.append(name)
	return names


## The tags that are not tally tags, in the vocabulary's order.
func plain_tags() -> Array[String]:
	var names: Array[String] = []
	for name in tag_names():
		if not is_tally(name):
			names.append(name)
	return names


func is_tally(tag: String) -> bool:
	return tags.has(tag) and tags[tag].get("action") == TALLY


func note_required(tag: String) -> bool:
	return tags.has(tag) and tags[tag].get("note_required") == true


func describe(tag: String) -> String:
	return str(tags.get(tag, {}).get("description", ""))


## Gives model [param key] the verdict [param tag], with [param note] and
## [param in_source_image] (the problem was already visible in the source
## image), dated today, and writes the verdicts at once. A verdict it
## already had moves to the end of its previous ones. Returns "" or why it
## was refused (an unknown or approved model, an unknown tag, a missing
## note), writing nothing.
func set_verdict(key: String, tag: String, note := "", in_source_image := false) -> String:
	if not _models.has(key) or not _models[key].draft:
		return "no cleaned model %s waiting for a verdict" % key
	if not tags.has(tag):
		return "unknown tag \"%s\"" % tag
	if note_required(tag) and note.strip_edges() == "":
		return "a \"%s\" verdict needs a note" % tag
	var verdict := {tag = tag, note = note.strip_edges(), in_source_image = in_source_image,
		date = Time.get_date_string_from_system(), files = _models[key].files.duplicate()}
	if verdicts.has(key):
		var old: Dictionary = verdicts[key].duplicate(true)
		var previous: Array = old.get("previous", [])
		old.erase("previous")
		previous.append(old)
		verdict.previous = previous
	verdicts[key] = verdict
	return _write_reviews()


## The levels of detail of detailed prop [param key] as Godot imported it
## (#352), from the full mesh to the coarsest, each a mesh of its own (see
## [method levels_of]); empty when the prop is not imported.
func import_levels(key: String) -> Array[ArrayMesh]:
	var path := ProjectSettings.localize_path(str(model(key).get("glb", "")))
	if not ResourceLoader.exists(path):
		return []
	var packed := load(path) as PackedScene
	if packed == null:
		return []
	var scene := packed.instantiate()
	var found := scene.find_children("*", "MeshInstance3D", true, false)
	var mesh := (found[0] as MeshInstance3D).mesh as ArrayMesh if found.size() == 1 else null
	scene.free()
	return levels_of(mesh) if mesh != null else [] as Array[ArrayMesh]


## [param mesh] at full detail, then at each level of detail it holds: its own
## vertices and materials with that level's triangles, and no levels, so that
## the renderer always draws all of it. Each surface has its own levels, with
## the edge length from which the renderer may use them; there is a step for
## every such length, in which each surface is at the coarsest level it allows,
## as when the mesh moves away.
static func levels_of(mesh: ArrayMesh) -> Array[ArrayMesh]:
	var surfaces: Array[Dictionary] = []
	var lengths: Array[float] = [0.0]
	for i in mesh.get_surface_count():
		var surface := RenderingServer.mesh_get_surface(mesh.get_rid(), i)
		surfaces.append(surface)
		for level: Dictionary in surface.get("lods", []):
			if not lengths.has(level.edge_length):
				lengths.append(level.edge_length)
	lengths.sort()
	var levels: Array[ArrayMesh] = []
	for length in lengths:
		var made := ArrayMesh.new()
		for i in surfaces.size():
			var arrays := mesh.surface_get_arrays(i)
			var reached := 0.0
			for level: Dictionary in surfaces[i].get("lods", []):
				if level.edge_length <= length and level.edge_length > reached:
					reached = level.edge_length
					arrays[Mesh.ARRAY_INDEX] = _indices(level.index_data, surfaces[i].vertex_count)
			made.add_surface_from_arrays(mesh.surface_get_primitive_type(i), arrays)
			made.surface_set_material(i, mesh.surface_get_material(i))
		levels.append(made)
	return levels


## The indices in [param bytes], as the renderer stores them: 2 bytes each for
## a surface of at most 65,536 vertices, else 4.
static func _indices(bytes: PackedByteArray, vertex_count: int) -> PackedInt32Array:
	if vertex_count > 65536:
		return bytes.to_int32_array()
	var indices := PackedInt32Array()
	indices.resize(bytes.size() / 2)
	for i in indices.size():
		indices[i] = bytes.decode_u16(i * 2)
	return indices


## The cleanup's report on model [param key] (its entry in
## cleanup_report.json beside the .glb), or empty.
func report(key: String) -> Dictionary:
	if not _models.has(key):
		return {}
	var data: Variant = _read_json(String(_models[key].glb).get_base_dir().path_join(REPORT_NAME))
	if not data is Dictionary:
		return {}
	var entry: Variant = data.get(_models[key].stem)
	return entry if entry is Dictionary else {}


## The report's numbers for model [param key], one row each: {label, text,
## flagged (past its bound)}; one row saying so when there is no report. For
## a detailed prop the report is of the cleanup's model that it replaced.
func numbers(key: String) -> Array[Dictionary]:
	if model(key).get("detailed", false):
		return [{label = "Report", text = "built again in more detail, so the cleanup's numbers don't apply",
			flagged = false}]
	return report_rows(report(key))


## The rows of [param entry], a model's report (see [method numbers]).
static func report_rows(entry: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if entry.is_empty():
		rows.append({label = "Report", text = "no cleanup report for this model", flagged = false})
		return rows
	var bounds: Dictionary = entry.get("bounds", {}) if entry.get("bounds") is Dictionary else {}
	var lods: Array = entry.get("lods", []) if entry.get("lods") is Array else []
	if not lods.is_empty():
		var parts := PackedStringArray()
		for i in lods.size():
			parts.append("LOD%d %d" % [i, int(lods[i])])
		var ceiling: Variant = entry.get("ceiling")
		var over: bool = ceiling is float and float(lods[0]) > ceiling
		rows.append({label = "Triangles", flagged = over, text = ", ".join(parts)
			+ (" (ceiling %d)" % int(ceiling) if ceiling is float else "")})
	var error: Variant = entry.get("error")
	if error is float:
		var tolerance: Variant = entry.get("tolerance")
		rows.append({label = "Error", flagged = tolerance is float and error > tolerance,
			text = "%.2f%% of its size" % (error * 100.0)
				+ (" (tolerance %s%%)" % snappedf(tolerance * 100.0, 0.01) if tolerance is float else "")})
	rows.append(_before_after("Lean", entry.get("lean"), bounds.get("lean_deg"), "%.1f°", "not squared up"))
	rows.append(_before_after("Oval", entry.get("oval"), bounds.get("oval"), "%.3f", "not rounded up"))
	var pieces: Variant = entry.get("pieces")
	var fragments: Variant = entry.get("fragments")
	if pieces is float or fragments is Dictionary:
		var text := ""
		var flagged := false
		if pieces is float:
			text = "%d piece%s" % [int(pieces), "" if int(pieces) == 1 else "s"]
			flagged = bounds.get("pieces") is float and float(pieces) > float(bounds.pieces)
		if fragments is Dictionary:
			var area := float(fragments.get("dropped_area", 0.0))
			text += "%s%d dropped (%.2f%% of the area)" % ["; " if text else "", int(fragments.get("dropped", 0)),
				area * 100.0]
			flagged = flagged or (bounds.get("dropped_area") is float and area > bounds.dropped_area)
		rows.append({label = "Fragments", text = text, flagged = flagged})
	# Cast shadows the cleanup dropped from the model's base (#143), and how
	# many of them were fused to it (#144): what it did, not a defect, so
	# never flagged.
	var shadows: Variant = entry.get("shadows")
	if shadows is Dictionary:
		var dropped := int(shadows.get("dropped", 0))
		var fused := int(shadows.get("fused", 0))
		rows.append({label = "Shadows", flagged = false, text = "none dropped" if dropped == 0
			else "%d dropped from its base%s (%.2f%% of the area)" % [dropped,
				" (%d fused to it)" % fused if fused else "", float(shadows.get("dropped_area", 0.0)) * 100.0]})
	return rows


static func _before_after(label: String, value: Variant, bound: Variant, format: String, none: String) -> Dictionary:
	if not value is Array or value.size() != 2:
		return {label = label, text = none, flagged = false}
	return {label = label, text = (format % value[0]) + " → " + (format % value[1])
		+ ((" (at most " + format + ")") % bound if bound is float else ""),
		flagged = bound is float and value[1] > bound}


## The source image of model [param key]:
## <asset_data>/<batch>/<id>_<n>.png (never committed; it may be missing).
func source_image_path(key: String) -> String:
	if not _models.has(key):
		return ""
	return asset_data.path_join(_models[key].batch).path_join(_models[key].stem + ".png")


## The queue's estimate, asset_queue.py estimate --json: {estimate} (the
## parsed JSON), or {error} (what python3 or the script said) when it
## fails.
func estimate() -> Dictionary:
	var args := PackedStringArray(["-I", queue_script, "estimate", "--json", "--root", root, "--tags", tags_path,
		"--timings", timings_path])
	var output := []
	var code := OS.execute(python, args, output, true)
	var text := "".join(output).strip_edges()
	if code != 0:
		if code == -1 or code == 127:
			return {error = "can't run %s" % python}
		return {error = text if text != "" else "%s exited with status %d" % [python, code]}
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary or not parsed.get("laptop_hours") is Array:
		return {error = "estimate --json printed no estimate: " + text}
	return {estimate = parsed}


## [param hours], a [low, high] range, as "1.2–1.8 h" (or minutes under
## 1.5 h).
static func hours_text(hours: Array) -> String:
	var low := float(hours[0])
	var high := float(hours[1])
	if high < 1.5:
		return _span(low * 60.0, high * 60.0, "%.0f") + " min"
	return _span(low, high, "%.1f") + " h"


## [param usd], a [low, high] range, as "$1.20–$1.80".
static func cost_text(usd: Array) -> String:
	return _span(float(usd[0]), float(usd[1]), "$%.2f")


static func _span(low: float, high: float, format: String) -> String:
	var a := format % low
	var b := format % high
	return a if a == b else a + "–" + b


func _path(relative: String) -> String:
	return root.path_join(relative)


func _abs(res: String) -> String:
	return root.path_join(res.trim_prefix("res://"))


## {key: model} for every generated model in the manifest's [param assets]:
## a .glb of one of the two tools with its provenance; its files are every
## entry of theirs with the same batch, id and variant.
func _cleaned_models(assets: Dictionary) -> Dictionary:
	var found := {}
	for path: String in assets:
		var entry: Variant = assets[path]
		if not entry is Dictionary or not entry.get("tool") in [CLEANUP_TOOL, DETAILED_TOOL]:
			continue
		if not (entry.get("batch") is String and entry.get("id") is String and entry.get("variant") is float):
			continue
		var stem := "%s_%d" % [entry.id, int(entry.variant)]
		var key := "%s/%s" % [entry.batch, stem]
		var model: Dictionary = found.get(key, {key = key, batch = entry.batch, stem = stem, glb = "",
			files = [] as Array[String], draft = true, approved = true, detailed = false})
		model.files.append(path)
		model.detailed = model.detailed or entry.tool == DETAILED_TOOL
		model.draft = model.draft and entry.get("status") == "draft"
		model.approved = model.approved and entry.get("status") == "approved"
		if path.ends_with(".glb"):
			model.glb = _abs(path)
		found[key] = model
	for key: String in found.keys():
		if found[key].glb == "":
			found.erase(key)
		else:
			found[key].files.sort()
	return found


## Writes the verdicts as asset_queue.py does: one line per verdict,
## sorted by key, each verdict's keys in its order.
func _write_reviews() -> String:
	var keys := verdicts.keys()
	keys.sort()
	var lines := PackedStringArray()
	for key: String in keys:
		lines.append("\t\t%s: %s" % [JSON.stringify(key), _dump(_ordered(verdicts[key]))])
	var body := "{\n" + ",\n".join(lines) + "\n\t}" if not lines.is_empty() else "{}"
	var text := "{\n\t\"_comment\": %s,\n\t\"verdicts\": %s\n}\n" % [JSON.stringify(_comment), body]
	var file := FileAccess.open(_path(REVIEWS), FileAccess.WRITE)
	if file == null:
		return "can't write %s: %s" % [_path(REVIEWS), error_string(FileAccess.get_open_error())]
	file.store_string(text)
	file.close()
	return ""


static func _ordered(verdict: Dictionary) -> Dictionary:
	var out := {}
	for key in VERDICT_KEYS:
		if verdict.has(key):
			out[key] = verdict[key]
	var rest: Array = verdict.keys().filter(func(key: String) -> bool: return not VERDICT_KEYS.has(key))
	rest.sort()
	for key: String in rest:
		out[key] = verdict[key]
	if out.get("previous") is Array:
		out.previous = out.previous.map(func(old: Variant) -> Variant:
			return _ordered(old) if old is Dictionary else old)
	return out


## [param value] as JSON, the way Python's json.dumps writes it (", " and
## ": " between items), so the file reads the same whoever wrote it.
static func _dump(value: Variant) -> String:
	if value is Dictionary:
		var items := PackedStringArray()
		for key: Variant in value:
			items.append("%s: %s" % [JSON.stringify(str(key)), _dump(value[key])])
		return "{" + ", ".join(items) + "}"
	if value is Array:
		var items := PackedStringArray()
		for item: Variant in value:
			items.append(_dump(item))
		return "[" + ", ".join(items) + "]"
	return JSON.stringify(value)


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))

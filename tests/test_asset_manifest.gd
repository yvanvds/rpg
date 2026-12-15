extends GutTest
## The asset manifest (tools/asset_manifest.json, docs/DESIGN.md, "Asset
## lifecycle") lists every generated asset with the tool that made it and
## its status, and the hand-made files that share their directories. Every
## file in a generated-asset directory ([constant GENERATED_DIRS]) is in one
## of the two lists, and every file either list names exists. .import files
## are Godot's, not ours, and are ignored; so is the cleanup's report
## ([constant BUILD_DATA]), which is build data beside the assets, not an
## asset.

const MANIFEST := "res://tools/asset_manifest.json"
## Scanned recursively: the directories the build-time tools write to.
const GENERATED_DIRS: Array[String] = [
	"res://assets/gear/",
	"res://assets/mossbrook_props/",
	"res://assets/mossbrook_items/",
	"res://assets/mossbrook_portraits/",
	"res://assets/characters/base_body/",
	"res://assets/trees/",
	# The cleaned output of the AI asset pipeline (tools/blender/cleanup_generated.py),
	# once a batch is committed.
	"res://assets/generated/",
]
const STATUSES: Array[String] = ["draft", "approved"]
## Files the tools keep beside their assets that are not assets: the
## cleanup's report on each batch's models (tools/blender/cleanup_generated.py,
## read by the triage app, #135).
const BUILD_DATA: Array[String] = ["cleanup_report.json"]

var _manifest: Dictionary


func before_all() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	_manifest = parsed if parsed is Dictionary else {}


func test_manifest_parses() -> void:
	assert_true(_manifest.get("assets") is Dictionary, "the manifest has an \"assets\" object")
	assert_true(_manifest.get("hand_made") is Array, "the manifest has a \"hand_made\" array")


func test_every_file_in_a_generated_dir_is_listed() -> void:
	var assets: Dictionary = _manifest.get("assets", {})
	var hand_made: Array = _manifest.get("hand_made", [])
	var found := 0
	for dir in GENERATED_DIRS:
		for path in _files_in(dir):
			found += 1
			assert_true(assets.has(path) or hand_made.has(path),
				"%s is not in %s: add it to \"assets\" (or \"hand_made\")" % [path, MANIFEST])
	assert_gt(found, 0, "the generated-asset directories hold files")


func test_every_listed_file_exists() -> void:
	var paths: Array = _manifest.get("assets", {}).keys() + _manifest.get("hand_made", [])
	for path: String in paths:
		assert_true(FileAccess.file_exists(path), "%s names %s, which does not exist" % [MANIFEST, path])


func test_each_asset_has_a_tool_and_a_status() -> void:
	var assets: Dictionary = _manifest.get("assets", {})
	assert_gt(assets.size(), 0, "the manifest lists assets")
	for path: String in assets:
		var entry: Variant = assets[path]
		if not entry is Dictionary:
			fail_test("%s: entry is not an object" % path)
			continue
		var tool: String = entry.get("tool", "")
		assert_true(tool.begins_with("res://tools/") and FileAccess.file_exists(tool),
			"%s: its tool \"%s\" is a script under res://tools/" % [path, tool])
		assert_has(STATUSES, entry.get("status", ""), "%s: its status is draft or approved" % path)


func test_no_file_is_both_generated_and_hand_made() -> void:
	var assets: Dictionary = _manifest.get("assets", {})
	for path: String in _manifest.get("hand_made", []):
		assert_false(assets.has(path), "%s is listed both as generated and as hand-made" % path)


func test_a_file_missing_from_the_manifest_is_caught() -> void:
	# The scan sees every file, nested ones included: an icon is listed by
	# its path under icons/.
	var files := _files_in("res://assets/mossbrook_items/")
	assert_has(files, "res://assets/mossbrook_items/icons/amulet.png")
	assert_does_not_have(files, "res://assets/mossbrook_items/icons/amulet.png.import")


## Every file under [param dir], recursively, less .import files and
## [constant BUILD_DATA]; none when the directory is not there (yet).
func _files_in(dir: String) -> Array[String]:
	var out: Array[String] = []
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() != "import" and not BUILD_DATA.has(file):
			out.append(dir + file)
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_files_in(dir + sub + "/"))
	return out

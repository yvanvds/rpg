extends GutTest
## The library check (docs/design/assets.md; #269): the asset manifest
## (tools/asset_manifest.json) and the files in the generated-asset directories
## agree. It is the only test that goes over every asset, and it runs with the
## game tests, on every change. So it reads the manifest and the lists of files,
## and never opens an asset: it stays quick with thousands of them.
##
## - Every file in a generated-asset directory ([constant GENERATED_DIRS]) is
##   listed, as generated or as hand-made and not as both, and every file the
##   manifest lists exists, in one of those directories.
## - Every generated file has a tool, which exists, and a status.
## - A model of the AI pipeline's cleanup is listed with its four files, all
##   with the same provenance (#147).
## - The manifest is written as the tools write it, so that a tool that records
##   an asset changes only its lines.
##
## .import files are Godot's, not ours, and are ignored; so is the cleanup's
## report ([constant BUILD_DATA]), build data beside the assets.
##
## A new asset brings no test of its own: tools/check_asset.gd measures it, by
## hand, before it is approved.

const AssetManifest := preload("res://tools/asset_manifest.gd")
## Scanned recursively: the directories the build-time tools write to.
const GENERATED_DIRS: Array[String] = [
	"res://assets/gear/",
	"res://assets/hair/",
	"res://assets/mossbrook_props/",
	"res://assets/mossbrook_items/",
	"res://assets/mossbrook_portraits/",
	"res://assets/characters/base_body/",
	"res://assets/characters/dryad/",
	"res://assets/characters/animations/",
	"res://assets/bridges/",
	"res://assets/trees/",
	"res://assets/plants/",
	"res://assets/fallen/",
	"res://assets/farm/",
	"res://assets/rocks/",
	"res://assets/wonders/",
	"res://assets/ground/",
	"res://assets/houses/",
	"res://assets/plots/",
	# The cleaned output of the AI asset pipeline (tools/blender/cleanup_generated.py),
	# once a batch is committed.
	"res://assets/generated/",
]
const STATUSES: Array[String] = ["draft", "approved"]
## Files the tools keep beside their assets that are not assets: the
## cleanup's report on each batch's models (tools/blender/cleanup_generated.py,
## read by the triage app, #135).
const BUILD_DATA: Array[String] = ["cleanup_report.json"]
## The AI asset pipeline's cleanup, and the files of each model it writes:
## <id>_<n> and these (#147).
const CLEANUP := "res://tools/blender/cleanup_generated.py"
const CLEANUP_SUFFIXES: Array[String] = [".glb", "_albedo.png", "_normal.png", "_condition.png"]
const PROVENANCE: Array[String] = ["status", "batch", "id", "variant", "image_sha256"]
## A library of its own for the tests that break one, and how many assets the
## last of them gives it and the most it may take (milliseconds): far more than
## it needs, for a loaded machine.
const SCRATCH := "user://test_asset_manifest/"
const MANY := 5000
const MANY_MSEC := 5000


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


## Every file under [param dir], recursively, less .import files and
## [constant BUILD_DATA]; none when the directory is not there (yet).
static func files_in(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() != "import" and not BUILD_DATA.has(file):
			out.append(dir + file)
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(files_in(dir + sub + "/"))
	return out


## What is wrong between [param manifest] and the files in [param dirs], a line
## each.
static func library_problems(manifest: RefCounted, dirs: Array[String]) -> PackedStringArray:
	var problems := PackedStringArray()
	var assets: Dictionary = manifest.assets
	var on_disk := {}
	for dir in dirs:
		for path in files_in(dir):
			on_disk[path] = true
	var hand_made := {}
	for path: String in manifest.hand_made:
		hand_made[path] = true
		if assets.has(path):
			problems.append("%s is listed both as generated and as hand-made" % path)
	for path: String in on_disk:
		if not assets.has(path) and not hand_made.has(path):
			problems.append("%s is not listed: add it to \"assets\" (or \"hand_made\")" % path)
	for path: String in assets.keys() + hand_made.keys():
		if not on_disk.has(path):
			problems.append("%s is listed, but is not a file in a generated-asset directory" % path)
	var tools := {}
	for path: String in assets:
		if not assets[path] is Dictionary:
			problems.append("%s: its entry is not an object" % path)
			continue
		var entry: Dictionary = assets[path]
		var tool: String = entry.get("tool", "")
		if not tools.has(tool):
			tools[tool] = tool.begins_with("res://tools/") and FileAccess.file_exists(tool)
		if not tools[tool]:
			problems.append("%s: its tool \"%s\" is not a script under res://tools/" % [path, tool])
		if not entry.get("status", "") in STATUSES:
			problems.append("%s: its status \"%s\" is not draft or approved" % [path, entry.get("status", "")])
		if tool == CLEANUP and path.ends_with(".glb"):
			for suffix in CLEANUP_SUFFIXES:
				var file := path.get_basename() + suffix
				var other: Variant = assets.get(file)
				if not other is Dictionary:
					problems.append("%s: %s is not listed with it" % [path, file.get_file()])
				elif PROVENANCE.any(func(key: String) -> bool: return other.get(key) != entry.get(key)):
					problems.append("%s: %s has another status or provenance" % [path, file.get_file()])
	return problems


func test_the_manifest_and_the_asset_files_agree() -> void:
	var manifest: RefCounted = AssetManifest.open()
	assert_gt(manifest.assets.size(), 0, "the manifest lists assets")
	assert_eq("\n".join(library_problems(manifest, GENERATED_DIRS)), "")


func test_the_manifest_is_written_as_it_is_committed() -> void:
	assert_true(AssetManifest.open().to_text() == FileAccess.get_file_as_string(AssetManifest.PATH),
		"writing %s gives the same text, so a tool that records an asset changes only its lines" % AssetManifest.PATH)


## A library in [constant SCRATCH] with [param count] props, a cleaned model,
## a licence and a file Godot imported, and its manifest.
func _library(count: int) -> RefCounted:
	after_all()
	var dir := SCRATCH + "props/"
	DirAccess.make_dir_recursive_absolute(dir + "batch")
	var manifest: RefCounted = AssetManifest.new()
	for i in count:
		manifest.assets["%sprop_%d.glb" % [dir, i]] = {"tool": "res://tools/generate_props.gd", "status": "approved"}
	for suffix in CLEANUP_SUFFIXES:
		manifest.assets[dir + "batch/jar_1" + suffix] = {"tool": CLEANUP, "status": "draft", "batch": "b_01", "id": "jar",
			"variant": 1, "image_sha256": "ab"}
	manifest.hand_made = [dir + "LICENSE.txt"]
	for path: String in manifest.assets.keys() + manifest.hand_made + [dir + "prop_0.glb.import", dir + "batch/cleanup_report.json"]:
		FileAccess.open(path, FileAccess.WRITE).close()
	return manifest


func test_it_finds_what_is_wrong_with_a_library() -> void:
	var dirs: Array[String] = [SCRATCH + "props/"]
	assert_eq(library_problems(_library(2), dirs), PackedStringArray(), "a library in order")
	var broken := {
		"batch/new.glb is not listed": func(_m: RefCounted) -> void:
			FileAccess.open(dirs[0] + "batch/new.glb", FileAccess.WRITE).close(),
		"prop_1.glb is listed, but is not a file": func(_m: RefCounted) -> void:
			DirAccess.remove_absolute(dirs[0] + "prop_1.glb"),
		"both as generated and as hand-made": func(m: RefCounted) -> void: m.hand_made.append(dirs[0] + "prop_0.glb"),
		"its tool \"res://tools/gone.gd\"": func(m: RefCounted) -> void:
			m.assets[dirs[0] + "prop_0.glb"].tool = "res://tools/gone.gd",
		"its tool \"\"": func(m: RefCounted) -> void: m.assets[dirs[0] + "prop_0.glb"].erase("tool"),
		"its status \"\"": func(m: RefCounted) -> void: m.assets[dirs[0] + "prop_0.glb"].erase("status"),
		"its status \"fine\"": func(m: RefCounted) -> void: m.assets[dirs[0] + "prop_0.glb"].status = "fine",
		"its entry is not an object": func(m: RefCounted) -> void: m.assets[dirs[0] + "prop_0.glb"] = "approved",
		"jar_1_normal.png has another status": func(m: RefCounted) -> void:
			m.assets[dirs[0] + "batch/jar_1_normal.png"].status = "approved",
		"jar_1_albedo.png is not listed with it": func(m: RefCounted) -> void:
			m.assets.erase(dirs[0] + "batch/jar_1_albedo.png")
			DirAccess.remove_absolute(dirs[0] + "batch/jar_1_albedo.png"),
	}
	for problem: String in broken:
		var manifest := _library(2)
		broken[problem].call(manifest)
		var found := library_problems(manifest, dirs)
		assert_eq(found.size(), 1, "%s: %s" % [problem, found])
		assert_string_contains("\n".join(found), problem)


func test_it_stays_quick_with_thousands_of_assets() -> void:
	var manifest := _library(MANY)
	var started := Time.get_ticks_msec()
	assert_eq(library_problems(manifest, [SCRATCH + "props/"] as Array[String]), PackedStringArray())
	assert_gt(manifest.to_text().length(), MANY)
	var took := Time.get_ticks_msec() - started
	gut.p("%d assets in %d ms" % [MANY, took])
	assert_lt(took, MANY_MSEC, "%d assets" % MANY)

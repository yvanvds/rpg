extends GutTest
## tools/blender/cleanup_generated.py (docs/ASSET_PIPELINE.md, "The
## cleanup"), which turns the AI asset pipeline's raw models into game
## assets, one Blender worker per model.
##
## - Without Blender (so in CI): a fake worker stands in for Blender, to
##   check what the run does around the workers: each asset's manifest
##   entries carry its provenance, a worker that crashes or uses too much
##   memory is stopped and reported while the run goes on, and a model that
##   needs a foliage approach is reported and skipped.
## - With Blender (locally; skipped when there is none): the real cleanup of
##   tools/blender/sample_dense_glb.py's messy, non-manifold, many-piece
##   chest, and of its shrub, which needs a foliage approach.

const CLEANUP := "res://tools/blender/cleanup_generated.py"
const SAMPLE := "res://tools/blender/sample_dense_glb.py"
const RUN_SH := "res://tools/blender/run.sh"
const BATCH := "res://tests/fixtures/asset_batches/cleanup_sample.json"
const SCRATCH := "user://test_cleanup_generated/"
const STEMS: Array[String] = ["sample_chest_1", "sample_shrub_1"]

## The fake worker: it gets Blender's arguments and the job file after
## --worker, and does what $FAKE_CLEANUP says for the model (stem=mode,
## comma-separated): ok (writes the asset), crash, hog (holds 400 MB) or
## foliage.
const FAKE_WORKER := """#!/usr/bin/env python3
import json, os, sys, time
job = json.load(open(sys.argv[sys.argv.index("--worker") + 1]))
modes = dict(item.split("=") for item in os.environ.get("FAKE_CLEANUP", "").split(",") if item)
mode = modes.get(job["name"], "ok")
result = {"status": "ok", "lines": [job["name"] + ": faked"], "lods": [100, 50, 25], "error": 0.004}
if mode == "crash":
    sys.exit(3)
if mode == "hog":
    hog = b"x" * (400 << 20)
    time.sleep(30)
if mode == "foliage":
    result = {"status": "foliage", "reason": "faked leaves", "lines": []}
else:
    os.makedirs(os.path.dirname(job["glb"]), exist_ok=True)
    for path in (job["glb"], job["condition"]):
        open(path, "w").write("fake")
json.dump(result, open(job["result"], "w"))
"""


func before_each() -> void:
	if OS.get_name() == "Windows":
		pending("the cleanup runs on Linux")
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))
	DirAccess.make_dir_recursive_absolute(_scratch(""))


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _has_python() -> bool:
	return OS.execute("sh", PackedStringArray(["-c", "command -v python3"])) == 0


func _has_blender() -> bool:
	return OS.execute("sh", PackedStringArray(["-c", "command -v \"${BLENDER:-blender}\""])) == 0


## Runs [param argv] under env with [param env] (NAME=value strings); returns
## [exit code, combined output].
func _run(env: Array, argv: Array) -> Array:
	var args := PackedStringArray()
	for item: String in env + argv:
		args.append(item)
	var output := []
	var code := OS.execute("env", args, output, true)
	return [code, "".join(output)]


## Lays out a batch's data the way the pipeline does: the kept images in
## images/, the raw models in images/models/; and an empty manifest.
func _fake_data() -> void:
	for stem in STEMS:
		_write(_scratch("images/%s.png" % stem), "an image of " + stem)
		_write(_scratch("images/models/%s.glb" % stem), "a raw model")
	_write(_scratch("manifest.json"), "{\"_comment\": \"a test manifest\", \"assets\": {}, \"hand_made\": []}")
	_write(_scratch("fake_blender"), FAKE_WORKER)
	OS.execute("chmod", PackedStringArray(["+x", _scratch("fake_blender")]))


## Runs the cleanup on the fake data with the fake worker; [param modes]
## is $FAKE_CLEANUP.
func _fake_run(modes: String, extra: Array = []) -> Array:
	return _run(["FAKE_CLEANUP=" + modes], ["python3", "-I", ProjectSettings.globalize_path(CLEANUP),
		"--batch", ProjectSettings.globalize_path(BATCH), "--in", _scratch("images/models"),
		"--out", _scratch("out"), "--manifest", _scratch("manifest.json"), "--blender", _scratch("fake_blender"),
		"--report", _scratch("report.json"), "--max-memory", "0.2", "--all"] + extra)


func _manifest_entry(stem: String, suffix: String) -> Dictionary:
	var assets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("manifest.json")))["assets"]
	for path: String in assets:
		if path.ends_with("/" + stem + suffix):
			return assets[path]
	return {}


func _report() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_scratch("report.json")))
	return parsed if parsed is Dictionary else {}


# --- Around the workers (no Blender) ------------------------------------------------


func test_each_asset_is_listed_as_a_draft_with_its_provenance() -> void:
	if not _has_python():
		pending("python3 is not available")
		return
	_fake_data()
	var result := _fake_run("")
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "2 of 2 cleaned up")
	for stem in STEMS:
		var sha := FileAccess.get_sha256(_scratch("images/%s.png" % stem))
		for suffix in [".glb", "_condition.png"]:
			var entry := _manifest_entry(stem, suffix)
			assert_eq(entry.get("status"), "draft", "%s%s is listed as a draft" % [stem, suffix])
			assert_eq(entry.get("tool"), "res://tools/blender/cleanup_generated.py")
			assert_eq(entry.get("batch"), "cleanup_sample", "its batch")
			assert_eq(entry.get("id"), stem.trim_suffix("_1"), "its asset's id")
			assert_eq(entry.get("variant"), 1.0, "its variant")
			assert_eq(entry.get("image_sha256"), sha, "the sha256 of its source image")


func test_a_run_that_would_record_an_asset_needs_its_source_image() -> void:
	if not _has_python():
		pending("python3 is not available")
		return
	_fake_data()
	DirAccess.remove_absolute(_scratch("images/sample_shrub_1.png"))
	var result := _fake_run("")
	assert_ne(result[0], 0, "it refuses: %s" % result[1])
	assert_string_contains(result[1], "sample_shrub_1: no source image")
	assert_false(FileAccess.file_exists(_scratch("out/sample_chest_1.glb")), "it refuses before cleaning anything up")


func test_a_worker_that_uses_too_much_memory_is_stopped_and_the_run_goes_on() -> void:
	if not _has_python():
		pending("python3 is not available")
		return
	if not DirAccess.dir_exists_absolute("/proc/self"):
		pending("the memory watch needs /proc")
		return
	_fake_data()
	var started := Time.get_ticks_msec()
	var result := _fake_run("sample_chest_1=hog")
	assert_eq(result[0], 1, "a failed model fails the run: %s" % result[1])
	assert_lt(Time.get_ticks_msec() - started, 20000, "the hog is stopped long before its 30 s are up")
	assert_string_contains(result[1], "sample_chest_1: FAILED: stopped: it used more than 0.2 GB of memory")
	assert_string_contains(result[1], "1 of 2 cleaned up")
	assert_eq(_report()["sample_chest_1"]["status"], "error")
	assert_eq(_report()["sample_shrub_1"]["status"], "ok", "the next model is still cleaned up")
	assert_eq(_manifest_entry("sample_chest_1", ".glb"), {}, "the failed model is not listed")
	assert_eq(_manifest_entry("sample_shrub_1", ".glb").get("status"), "draft")


func test_a_crash_and_a_foliage_model_are_reported_and_not_listed() -> void:
	if not _has_python():
		pending("python3 is not available")
		return
	_fake_data()
	var result := _fake_run("sample_chest_1=crash,sample_shrub_1=foliage")
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "sample_chest_1: FAILED: the worker exited with status 3")
	assert_string_contains(result[1], "sample_shrub_1: needs a foliage approach, not cleaned up: faked leaves")
	assert_string_contains(result[1], "0 of 2 cleaned up; 1 need a foliage approach (sample_shrub_1); 1 failed")
	assert_eq(_report()["sample_shrub_1"]["status"], "foliage")
	var assets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("manifest.json")))["assets"]
	assert_eq(assets, {}, "neither is listed")


func test_a_foliage_model_alone_does_not_fail_the_run() -> void:
	if not _has_python():
		pending("python3 is not available")
		return
	_fake_data()
	var result := _fake_run("sample_shrub_1=foliage")
	assert_eq(result[0], 0, "reported, not failed: %s" % result[1])
	assert_string_contains(result[1], "1 of 2 cleaned up; 1 need a foliage approach (sample_shrub_1)")


# --- The real cleanup (Blender) -----------------------------------------------------


func _blender(script: String, args: Array) -> Array:
	return _run([], [ProjectSettings.globalize_path(RUN_SH), ProjectSettings.globalize_path(script)] + args)


## The JSON chunk of the .glb at [param path].
func _glb_json(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 20:
		return {}
	var length := bytes.decode_u32(12)
	var parsed: Variant = JSON.parse_string(bytes.slice(20, 20 + length).get_string_from_utf8())
	return parsed if parsed is Dictionary else {}


## The vertices of the mesh named [param name] in the .glb at [param path],
## loaded as the game would (Y up, the front +Z).
func _glb_vertices(path: String, name: String) -> PackedVector3Array:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		return PackedVector3Array()
	var scene: Node = document.generate_scene(state)
	var found := PackedVector3Array()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		if node.name == name:
			found = (node as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	scene.free()
	return found


func test_cleanup_makes_the_messy_sample_chest_a_clean_prop_and_reports_the_shrub() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	var raw := _scratch("raw")
	for shape in ["chest", "shrub"]:
		var made := _blender(SAMPLE, ["--out", raw.path_join("sample_%s_1.glb" % shape), "--shape", shape])
		assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, "a foliage model does not fail the run: %s" % result[1])
	var report := _report()

	# The chest: within its tolerance, under its ceiling, its LODs fewer.
	var chest: Dictionary = report.get("sample_chest_1", {})
	assert_eq(chest.get("status"), "ok", result[1])
	if chest.get("status") != "ok":
		return
	var lods: Array = chest["lods"]
	assert_eq(lods.size(), 3, "LOD0, LOD1 and LOD2")
	assert_lte(lods[0], chest["ceiling"], "LOD0 is under its ceiling")
	assert_lt(lods[0], 2000.0, "a chest this plain needs far fewer triangles than the ceiling")
	assert_lt(lods[1], lods[0])
	assert_lt(lods[2], lods[1])
	assert_lte(chest["error"], chest["tolerance"], "LOD0 is within its tolerance of the shell")
	var chest_lines: String = result[1].get_slice("sample_chest_1: raw", 1).get_slice("sample_shrub_1: raw", 0)
	assert_string_contains(chest_lines, " fragments (",
		"the floating fragments (the cube above the chest, bits of the fin) are dropped")

	# Its .glb has an albedo and a normal map; the mask is beside it.
	var glb := out.path_join("sample_chest_1.glb")
	var gltf := _glb_json(glb)
	assert_eq(gltf.get("images", []).size(), 2, "the albedo and the normal map are in the .glb")
	var material: Dictionary = gltf.get("materials", [{}])[0]
	assert_true(material.get("pbrMetallicRoughness", {}).has("baseColorTexture"), "an albedo")
	assert_true(material.has("normalTexture"), "a normal map")
	var mask := Image.load_from_file(out.path_join("sample_chest_1_condition.png"))
	assert_not_null(mask, "the condition mask is beside the .glb")
	if mask != null:
		var most := Color(0, 0, 0)
		for y in range(0, mask.get_height(), 4):
			for x in range(0, mask.get_width(), 4):
				var c := mask.get_pixel(x, y)
				most = Color(maxf(most.r, c.r), maxf(most.g, c.g), maxf(most.b, c.b))
		assert_gt(most.r, 0.5, "R marks cavities")
		assert_gt(most.g, 0.5, "G marks edges")
		assert_gt(most.b, 0.5, "B marks the brass")

	# Upright, facing the front (+Z in Godot), its base flat at y = 0.
	var vertices := _glb_vertices(glb, "sample_chest_1_LOD0")
	assert_gt(vertices.size(), 0, "LOD0 loads")
	if vertices.is_empty():
		return
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	assert_almost_eq(box.position.y, 0.0, 0.001, "the origin is at the base")
	assert_almost_eq(box.size.x, 0.9, 0.01, "it is 0.9 m wide, along x")
	assert_lt(box.size.y, 0.7, "it is not taller than the chest: the fragment above it is gone")
	var front := box.end.z
	var bottom_xs := []
	for v in vertices:
		if v.z > front - 0.01:
			assert_lt(absf(v.x), 0.1, "only the lock, in the middle of the front, is foremost")
		if v.y < 0.01:
			bottom_xs.append(v.x)
	assert_gt(bottom_xs.max() - bottom_xs.min(), 0.8, "its flat base spans its width: it stands upright")

	# The shrub needs a foliage approach.
	var shrub: Dictionary = report.get("sample_shrub_1", {})
	assert_eq(shrub.get("status"), "foliage", result[1])
	assert_string_contains(str(shrub.get("reason")), "breaks off into fragments")
	assert_false(FileAccess.file_exists(out.path_join("sample_shrub_1.glb")), "nothing is written for it")

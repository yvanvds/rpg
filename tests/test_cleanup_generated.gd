extends CleanupTest
## tools/blender/cleanup_generated.py without Blender (so in CI): a fake
## worker stands in for it, to check what the run does around the workers:
## each asset's manifest entries (its .glb and its three PNG textures beside
## it, #147) carry its provenance, a worker that crashes or uses too much
## memory is stopped and reported while the run goes on, and a model that
## needs a foliage approach is reported and skipped. And the committed
## mannequin bust that busts are turned by (#96) is symmetric, faces the
## front and says where it came from.

## The mannequin bust the cleanup turns hair and beards by (#96).
const MANNEQUIN := "res://tools/blender/mannequin_bust.json"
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
    for path in (job["glb"], job["albedo"], job["normal"], job["condition"]):
        open(path, "w").write("fake")
json.dump(result, open(job["result"], "w"))
"""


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
		for suffix in SUFFIXES:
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


func test_the_report_is_kept_beside_the_assets_and_an_only_run_updates_its_models() -> void:
	if not _has_python():
		pending("python3 is not available")
		return
	_fake_data()
	var result := _fake_run("sample_shrub_1=foliage")
	assert_eq(result[0], 0, result[1])
	var path := _scratch("out/cleanup_report.json")
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(kept is Dictionary, "the report is kept beside the assets, for the triage app (#135)")
	if not kept is Dictionary:
		return
	assert_eq(kept, _report(), "the same as --report's")
	assert_eq(kept["sample_chest_1"]["bounds"],
		{"lean_deg": 1.0, "oval": 1.02, "pieces": 1.0, "dropped_area": 0.01}, "with the bounds the app flags by")

	result = _run(["FAKE_CLEANUP=sample_chest_1=crash"], ["python3", "-I", ProjectSettings.globalize_path(CLEANUP),
		"--batch", ProjectSettings.globalize_path(BATCH), "--in", _scratch("images/models"), "--out", _scratch("out"),
		"--manifest", _scratch("manifest.json"), "--blender", _scratch("fake_blender"), "--only", "sample_chest_1"])
	assert_eq(result[0], 1, result[1])
	kept = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_eq(kept["sample_chest_1"]["status"], "error", "the model the run cleaned up gets its new result")
	assert_eq(kept["sample_shrub_1"]["status"], "foliage", "the others keep theirs")


func test_the_mannequin_bust_is_symmetric_faces_the_front_and_says_where_it_came_from() -> void:
	var bust: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANNEQUIN))
	assert_true(bust is Dictionary, "it is a JSON object")
	if not bust is Dictionary:
		return
	assert_string_ends_with(bust.get("source", ""), ".glb", "it names the raw model it was taken from")
	assert_eq(str(bust.get("source_sha256", "")).length(), 64, "and that model's sha256")
	var points: Array = bust.get("points", [])
	assert_eq(points.size(), 2000)
	# Each point's mirror image in x = 0 is a point too.
	var keys := {}
	for p: Array in points:
		keys["%d,%d,%d" % [roundi(p[0] * 1e5), roundi(p[1] * 1e5), roundi(p[2] * 1e5)]] = true
	var unmatched := 0
	for p: Array in points:
		if not keys.has("%d,%d,%d" % [-roundi(p[0] * 1e5), roundi(p[1] * 1e5), roundi(p[2] * 1e5)]):
			unmatched += 1
	assert_eq(unmatched, 0, "it is symmetric about x = 0")
	# It faces -Y: its foremost point is its nose, in the middle of its face.
	var foremost: Array = points[0]
	for p: Array in points:
		if p[1] < foremost[1]:
			foremost = p
	assert_lt(absf(foremost[0]), 0.03, "its foremost point is in the middle: %s" % [foremost])
	assert_gt(foremost[2], 0.0, "above the centroid, on its face: %s" % [foremost])

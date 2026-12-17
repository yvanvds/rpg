extends GutTest
## The estimate of a queue session (#134; docs/ASSET_PIPELINE.md, "Estimating
## a session"): tools/asset_pipeline/asset_queue.py estimate and
## record-session, run on a scratch project (--root) and a scratch copy of
## timings.json (--timings). The laptop stays on longer than the GPU runs,
## because the cleanup runs on it afterwards; texture kinds have no 3D step;
## the extensions archive shortens the setup; recorded sessions replace the
## starting figures; an empty queue estimates zero.

const QUEUE_PY := "res://tools/asset_pipeline/asset_queue.py"
const TIMINGS := "res://tools/asset_pipeline/timings.json"
const TWO_IMAGES := "res://tests/fixtures/asset_batches/two_images.json"
const QUEUE_01_MODELS_LOG := "res://tests/fixtures/asset_logs/queue_01_images_to_3d.log"
const SCRATCH := "user://test_asset_queue_estimate/"

var _root := ""


func before_each() -> void:
	if OS.get_name() == "Windows":
		pending("the pipeline runs on Linux")
		return
	_root = ProjectSettings.globalize_path(SCRATCH)
	OS.execute("rm", PackedStringArray(["-rf", _root]))
	_write("asset_batches/two_images.json", FileAccess.get_file_as_string(TWO_IMAGES))
	_write("tools/asset_reviews.json", "{\"_comment\": \"\", \"verdicts\": {}}\n")
	_write("tools/asset_manifest.json", "{\"_comment\": \"\", \"assets\": {}, \"hand_made\": []}\n")
	_write("timings.json", _starting_timings())
	_requests([])


## The committed timings.json without its recorded sessions: the tests work
## out what they expect from the starting figures, and the real sessions
## (asset_queue.py record-session, appended at the end of the file) would
## replace them. Text, not JSON.stringify, which writes integers as floats.
func _starting_timings() -> String:
	var text := FileAccess.get_file_as_string(TIMINGS)
	var sessions := RegEx.create_from_string("\"sessions\":\\s*\\[[\\s\\S]*\\]")
	assert_not_null(sessions.search(text), "timings.json ends with its sessions")
	return sessions.sub(text, "\"sessions\": []")


func after_each() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


func _path(relative: String) -> String:
	return _root.path_join(relative)


func _write(relative: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(_path(relative).get_base_dir())
	var f := FileAccess.open(_path(relative), FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _requests(requests: Array) -> void:
	_write("asset_batches/queue.json", JSON.stringify({"_comment": "", "requests": requests}, "\t") + "\n")


func _request(id: String, kind: String, framing: String, style: String = "painterly_v5",
		extra: Dictionary = {}) -> Dictionary:
	var request := {"id": id, "kind": kind, "prompt": "a " + id.replace("_", " "), "style": style,
		"framing": framing, "variants": 4, "seed": 100, "reason": "new", "source": "#134"}
	request.merge(extra, true)
	return request


func _stool() -> Dictionary:
	return _request("oak_stool", "prop", "prop_3q")


func _textures() -> Array:
	return [_request("oak_bark", "bark", "bark_flat", "painterly_texture_v1"),
		_request("oak_leaves", "leaf_cluster", "leaf_cluster_flat", "painterly_texture_v1")]


## Runs asset_queue.py [args] on the scratch project and timings; returns
## [exit code, combined output], or null when there is no python3.
func _queue(args: Array, root: String = _root, timings: String = "") -> Variant:
	var argv := PackedStringArray(["-I", ProjectSettings.globalize_path(QUEUE_PY)])
	for arg: String in args:
		argv.append(arg)
	argv.append_array(["--root", root, "--timings", timings if timings else _path("timings.json")])
	var output := []
	var code := OS.execute("python3", argv, output, true)
	if code == -1 or code == 127:
		return null
	return [code, "".join(output)]


## estimate --json [extra], parsed; null (and the test pending) without python3.
func _estimate(extra: Array = []) -> Variant:
	var result: Variant = _queue(["estimate", "--json"] + extra)
	if result == null:
		pending("python3 is not available")
		return null
	assert_eq(result[0], 0, result[1])
	var parsed: Variant = JSON.parse_string(result[1])
	assert_true(parsed is Dictionary, "--json parses: " + result[1])
	return parsed


func _step(estimate: Dictionary, name: String) -> Variant:
	for step: Dictionary in estimate["steps"]:
		if step["step"] == name:
			return step
	return null


func test_the_committed_timings_are_valid() -> void:
	var real := ProjectSettings.globalize_path("res://")
	var result: Variant = _queue(["estimate"], real, ProjectSettings.globalize_path(TIMINGS))
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])


func test_json_has_the_laptop_hours_the_gpu_hours_and_the_cost() -> void:
	_requests([_stool()])
	var estimate: Variant = _estimate()
	if estimate == null:
		return
	for key in ["laptop_hours", "gpu_hours", "cost_usd"]:
		assert_eq(estimate[key].size(), 2, key + " is a range")
		assert_gt(estimate[key][0], 0.0, key)
		assert_true(estimate[key][0] <= estimate[key][1], key + " low <= high")
	assert_eq(estimate["counts"]["images"], 4.0)
	assert_eq(estimate["counts"]["models"], [1.0, 2.0], "the culling keeps one or two of an asset's images")


func test_the_laptop_stays_on_longer_than_the_gpu_runs() -> void:
	_requests([_stool()])
	var estimate: Variant = _estimate()
	if estimate == null:
		return
	var cleanup: Variant = _step(estimate, "cleanup:prop")
	assert_not_null(cleanup, "the cleanup of the prop is a step")
	assert_eq(cleanup["where"], "laptop")
	for i in [0, 1]:
		assert_almost_eq(estimate["laptop_hours"][i] - estimate["gpu_hours"][i],
			cleanup["seconds"][i] / 3600.0, 0.02, "the local cleanup is added to the GPU session")
		assert_gt(estimate["laptop_hours"][i], estimate["gpu_hours"][i])
	var text: Variant = _queue(["estimate"])
	assert_string_contains(text[1], "the laptop stays on: ")
	assert_string_contains(text[1], "cleanup:prop")


func test_a_queue_of_textures_has_no_3d_step() -> void:
	_requests(_textures())
	var estimate: Variant = _estimate()
	if estimate == null:
		return
	assert_eq(estimate["counts"]["models"], [0.0, 0.0])
	assert_eq(estimate["counts"]["textures"], [2.0, 4.0])
	assert_eq(estimate["counts"]["no_3d_kinds"], ["bark", "leaf_cluster"])
	for name in ["image_to_3d", "draco"]:
		assert_eq(_step(estimate, name)["seconds"], [0.0, 0.0], name + " takes no time")
	assert_eq(_step(estimate, "cut_out")["count"], [1.0, 2.0], "only the leaf cluster is cut out")
	for step: Dictionary in estimate["steps"]:
		assert_false(step["step"].begins_with("cleanup"), "no cleanup step: " + step["step"])
	assert_gt(_step(estimate, "finish_textures")["seconds"][1], 0.0)


func test_the_extensions_archive_shortens_the_setup() -> void:
	_requests([_stool()])
	var compile: Variant = _estimate()
	var archive: Variant = _estimate(["--extensions-archive"])
	if compile == null or archive == null:
		return
	assert_not_null(_step(compile, "setup_compile"))
	assert_null(_step(compile, "setup_archive"))
	assert_not_null(_step(archive, "setup_archive"))
	for i in [0, 1]:
		assert_lt(archive["gpu_hours"][i], compile["gpu_hours"][i])
		assert_lt(archive["laptop_hours"][i], compile["laptop_hours"][i])


func test_a_price_replaces_the_range() -> void:
	_requests([_stool()])
	var estimate: Variant = _estimate(["--price", "1.5"])
	if estimate == null:
		return
	assert_eq(estimate["gpu_usd_per_hour"], [1.5, 1.5])
	var storage: Array = estimate["storage_usd"]
	for i in [0, 1]:
		assert_almost_eq(estimate["cost_usd"][i], estimate["gpu_hours"][i] * 1.5 + storage[i], 0.02)


func test_an_empty_queue_estimates_zero_and_says_so() -> void:
	var estimate: Variant = _estimate()
	if estimate == null:
		return
	assert_true(estimate["empty"])
	for key in ["laptop_hours", "gpu_hours", "cost_usd"]:
		assert_eq(estimate[key], [0.0, 0.0], key)
	var text: Variant = _queue(["estimate"])
	assert_eq(text[0], 0)
	assert_string_contains(text[1], "no ready requests")


func test_a_reprompt_waiting_for_its_prompt_is_not_counted() -> void:
	_requests([_stool(), _request("old_crate", "container", "prop_3q", "painterly_v5",
		{"reason": "reprompt", "replaces": "props_01/old_crate", "needs_prompt": true, "source": "props_01/old_crate_1"})])
	var estimate: Variant = _estimate()
	if estimate == null:
		return
	assert_eq(estimate["ready"], 1.0)
	assert_eq(estimate["need_prompt"], 1.0)
	assert_eq(estimate["counts"]["images"], 4.0)


func test_the_verdicts_not_applied_yet_are_estimated_apart() -> void:
	# For the triage app (#135): what the triage would add.
	var verdict := {"note": "", "in_source_image": false, "date": "2026-12-15", "files": []}
	var reroll := verdict.merged({"tag": "reroll"}, true)
	var reprompt := verdict.merged({"tag": "reprompt", "note": "green panes"}, true)
	var applied := verdict.merged({"tag": "reroll", "applied": "2026-12-15"}, true)
	_write("tools/asset_reviews.json", JSON.stringify({"_comment": "", "verdicts": {
		"two_images/brass_lantern_1": reroll, "two_images/brass_lantern_2": applied}}))
	_requests([_stool()])
	var estimate: Variant = _estimate()
	if estimate == null:
		return
	var triage: Dictionary = estimate["triage"]
	assert_eq(triage["verdicts"], 1.0, "the applied verdict is done")
	assert_eq(triage["rerolls"], 1.0)
	assert_eq(triage["reprompts"], 0.0)
	assert_eq(triage["then"]["ready"], 2.0, "the stool and the lantern")
	assert_gt(triage["then"]["laptop_hours"][1], estimate["laptop_hours"][1])
	assert_eq(estimate["ready"], 1.0, "the queue's own estimate is unchanged")
	assert_eq(_read("asset_batches/queue.json").count("brass_lantern"), 0, "nothing is written")
	var text: Variant = _queue(["estimate"])
	assert_string_contains(text[1], "verdicts not applied yet: 1, adding rerolls: 1, reprompts: 0")

	# A reprompt counts once its prompt is rewritten, as it will be before the session.
	_write("tools/asset_reviews.json", JSON.stringify({"_comment": "", "verdicts": {
		"two_images/brass_lantern_1": reprompt}}))
	estimate = _estimate()
	assert_eq(estimate["triage"]["reprompts"], 1.0)
	assert_eq(estimate["triage"]["then"]["ready"], 2.0)

	# A verdict apply-reviews couldn't carry out is named.
	_write("tools/asset_reviews.json", JSON.stringify({"_comment": "", "verdicts": {
		"gone_01/crate_1": reroll}}))
	estimate = _estimate()
	assert_eq(estimate["triage"]["rerolls"], 0.0)
	assert_string_contains(str(estimate["triage"]["errors"]), "no batch gone_01")


func _read(relative: String) -> String:
	return FileAccess.get_file_as_string(_path(relative))


func test_recorded_sessions_replace_the_starting_figures() -> void:
	_requests([_stool()])
	_write("images.log", "generate_images.py: loading x\n"
		+ "generate_images.py: [1/2] /w/two_images/brass_lantern_1.png (9 s)\n"
		+ "generate_images.py: [2/2] /w/two_images/brass_lantern_2.png (18 s)\n")
	_write("models.log", "images_to_3d.py: [1/2] /w/models/brass_lantern_1.glb (45.0 -> 8.1 MB; 300 s)\n"
		+ "images_to_3d.py: [2/2] brass_lantern_2 FAILED (600 s); going on with the rest:\n")
	_write("report.json", JSON.stringify({"brass_lantern_1": {"status": "ok", "seconds": 100.0},
		"brass_lantern_2": {"status": "ok", "seconds": 140.0}}))
	var before: Variant = _estimate()
	if before == null:
		return
	assert_eq(_step(before, "images")["source"], "starting figure")
	var result: Variant = _queue(["record-session", "two_images", "--gpu", "RTX 4090", "--date", "2026-12-20",
		"--images-log", _path("images.log"), "--models-log", _path("models.log"),
		"--cleanup-report", _path("report.json"), "--step", "setup=20m", "--step", "culling=1m/2"])
	assert_eq(result[0], 0, result[1])
	var after: Variant = _estimate()
	var expected := {"images": 9.0, "image_to_3d": 300.0, "draco": 0.0, "cleanup:prop": 120.0,
		"setup_compile": 1200.0, "culling": 30.0}
	for name: String in expected:
		var step: Dictionary = _step(after, name)
		assert_almost_eq(step["seconds_per_unit"][1], expected[name], 0.01, name)
		assert_string_starts_with(step["source"], "recorded", name)
	assert_eq(_step(after, "fetch")["source"], "starting figure", "an unrecorded step keeps its figure")
	var sessions: Array = JSON.parse_string(FileAccess.get_file_as_string(_path("timings.json")))["sessions"]
	assert_eq(sessions.size(), 1)
	assert_eq(sessions[0]["gpu"], "RTX 4090")
	assert_eq(sessions[0]["date"], "2026-12-20")


## A log with several runs of the script (the runbook reruns it to retry what
## failed, appending to the same log) adds up each run's last time: each run's
## clock starts at 0 (#158). The fixture is queue_01's real images_to_3d.log
## (#153): 25 models in 4838 s, then 7 in 1486 s, 1 in 399 s and 1 in 174 s.
func test_a_log_with_several_runs_adds_up_their_times() -> void:
	var result: Variant = _queue(["record-session", "two_images", "--gpu", "RTX 4090", "--dry-run",
		"--models-log", ProjectSettings.globalize_path(QUEUE_01_MODELS_LOG)])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "records image_to_3d: 6897 s for 34 (202.9 s each)")
	assert_string_contains(result[1], "records draco: 0 s for 34")

	# A run starts at the script's "N to make" line even where the counter
	# doesn't fall back, and where the counter falls back without that line.
	_write("images.log", "generate_images.py: writes to /w/; 3 to make, 0 already made (or culled)\n"
		+ "generate_images.py: [1/3] /w/a_1.png (10 s)\n"
		+ "generate_images.py: writes to /w/; 2 to make, 1 already made (or culled)\n"
		+ "generate_images.py: [2/2] /w/a_3.png (25 s)\n"
		+ "generate_images.py: [1/1] /w/a_2.png (7 s)\n")
	result = _queue(["record-session", "two_images", "--gpu", "RTX 4090", "--dry-run",
		"--images-log", _path("images.log")])
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "records images: 42 s for 3")


func test_the_figure_is_the_median_of_the_recent_sessions() -> void:
	for seconds in ["2", "40", "8", "6"]:
		var result: Variant = _queue(["record-session", "two_images", "--gpu", "RTX 4090",
			"--step", "images=%s/1" % seconds])
		if result == null:
			pending("python3 is not available")
			return
		assert_eq(result[0], 0, result[1])
	_requests([_stool()])
	var estimate: Variant = _estimate()
	assert_almost_eq(_step(estimate, "images")["seconds_per_unit"][1], 7.0, 0.01, "median of 2, 40, 8 and 6")


func test_record_session_refuses_bad_steps_and_dry_run_writes_nothing() -> void:
	var before := FileAccess.get_file_as_string(_path("timings.json"))
	for args in [["--step", "images=30"], ["--step", "warp=3m"], ["--step", "cleanup:bark=1m/2"],
			["--step", "fetch=soon"], []]:
		var result: Variant = _queue(["record-session", "two_images", "--gpu", "RTX 4090"] + args)
		if result == null:
			pending("python3 is not available")
			return
		assert_eq(result[0], 2, "refused: %s: %s" % [args, result[1]])
	var missing: Variant = _queue(["record-session", "no_such_batch", "--gpu", "RTX 4090", "--step", "fetch=3m"])
	assert_eq(missing[0], 2, missing[1])
	var dry: Variant = _queue(["record-session", "two_images", "--gpu", "RTX 4090", "--step", "fetch=3m",
		"--dry-run"])
	assert_eq(dry[0], 0, dry[1])
	assert_string_contains(dry[1], "nothing written")
	assert_eq(FileAccess.get_file_as_string(_path("timings.json")), before)


func test_a_broken_timings_file_is_refused() -> void:
	var timings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TIMINGS))
	timings["steps"]["images"]["seconds"] = [6, 4]
	_write("timings.json", JSON.stringify(timings))
	var result: Variant = _queue(["estimate"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 2, result[1])
	assert_string_contains(result[1], "step \"images\"")

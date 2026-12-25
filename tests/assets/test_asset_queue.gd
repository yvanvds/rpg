extends GutTest
## The asset request queue and the triage verdicts (#133;
## docs/ASSET_PIPELINE.md, "Queue and triage"): tools/asset_pipeline/asset_queue.py
## run on a scratch project (--root) holding a copy of the two_images batch,
## a queue, verdicts and an asset manifest whose two cleaned lanterns exist
## as empty files. It validates the queue, the verdicts and the vocabulary,
## carries the verdicts out (keep approves, reroll and cleanup:<defect>
## queue a new seed, reprompt waits for a new prompt, drop removes), tallies
## the cleanup tags against review_tags.json's threshold, and turns the
## queue into a batch the pipeline accepts. --dry-run writes nothing.

const QUEUE_PY := "res://tools/asset_pipeline/asset_queue.py"
const GENERATE := "res://tools/asset_pipeline/generate_images.py"
const TAGS := "res://tools/asset_pipeline/review_tags.json"
const TWO_IMAGES := "res://tests/fixtures/asset_batches/two_images.json"
const SCRATCH := "user://test_asset_queue/"
const LANTERN := "res://assets/generated/two_images/brass_lantern_%d%s"
## The files of a cleaned model (tools/blender/cleanup_generated.py, #147):
## the .glb, the albedo and normal map it references, the condition mask.
const SUFFIXES: Array[String] = [".glb", "_albedo.png", "_normal.png", "_condition.png"]
## The materials of a detailed prop with glass (#347).
const MATERIALS: Array[String] = [".tres", "_glass.tres"]
const CLEANUP := "res://tools/blender/cleanup_generated.py"

var _root := ""


func before_each() -> void:
	if OS.get_name() == "Windows":
		pending("the pipeline runs on Linux")
		return
	_root = ProjectSettings.globalize_path(SCRATCH)
	OS.execute("rm", PackedStringArray(["-rf", _root]))
	_write("asset_batches/two_images.json", FileAccess.get_file_as_string(TWO_IMAGES))
	_write("asset_batches/queue.json", "{\"_comment\": \"\", \"requests\": []}\n")
	_write("tools/asset_reviews.json", "{\"_comment\": \"\", \"verdicts\": {}}\n")
	var assets := {}
	for n in [1, 2]:
		for suffix in SUFFIXES:
			var path: String = LANTERN % [n, suffix]
			_write(path.trim_prefix("res://"), "")
			_write(path.trim_prefix("res://") + ".import", "")
			assets[path] = {"tool": CLEANUP, "status": "draft", "batch": "two_images", "id": "brass_lantern",
				"variant": n, "image_sha256": "ab".repeat(32)}
	_write_json("tools/asset_manifest.json", {"_comment": "", "assets": assets, "hand_made": []})


func after_each() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


func _path(relative: String) -> String:
	return _root.path_join(relative)


func _write(relative: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(_path(relative).get_base_dir())
	var f := FileAccess.open(_path(relative), FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _write_json(relative: String, data: Variant) -> void:
	_write(relative, JSON.stringify(data, "\t") + "\n")


func _read_json(relative: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(_path(relative)))


func _verdict(tag: String, note: String = "", files: Array = []) -> Dictionary:
	return {"tag": tag, "note": note, "in_source_image": false, "date": "2026-12-15", "files": files}


func _verdicts(verdicts: Dictionary) -> void:
	_write_json("tools/asset_reviews.json", {"_comment": "", "verdicts": verdicts})


func _requests(requests: Array) -> void:
	_write_json("asset_batches/queue.json", {"_comment": "", "requests": requests})


## A waiting request for a new oak stool.
func _stool(extra: Dictionary = {}) -> Dictionary:
	var request := {"id": "oak_stool", "kind": "prop", "prompt": "three-legged oak stool", "style": "painterly_v5",
		"framing": "prop_3q", "variants": 2, "seed": 100, "reason": "new", "source": "#133"}
	request.merge(extra, true)
	return request


## Runs asset_queue.py [args] on the scratch project; returns [exit code,
## combined output], or null when there is no python3.
func _queue(args: Array, root: String = _root) -> Variant:
	var argv := PackedStringArray(["-I", ProjectSettings.globalize_path(QUEUE_PY)])
	for arg: String in args:
		argv.append(arg)
	argv.append_array(["--root", root])
	var output := []
	var code := OS.execute("python3", argv, output, true)
	if code == -1 or code == 127:
		return null
	return [code, "".join(output)]


## Every file under the scratch project, with its text.
func _snapshot(dir: String = _root) -> Dictionary:
	var files := {}
	for name in DirAccess.get_files_at(dir):
		files[dir.path_join(name)] = FileAccess.get_file_as_string(dir.path_join(name))
	for sub in DirAccess.get_directories_at(dir):
		files.merge(_snapshot(dir.path_join(sub)))
	return files


func test_the_committed_files_are_valid() -> void:
	var real := ProjectSettings.globalize_path("res://")
	for command in [["list"], ["tally"], ["apply-reviews", "--dry-run"]]:
		var result: Variant = _queue(command, real)
		if result == null:
			pending("python3 is not available")
			return
		assert_eq(result[0], 0, "%s on the repo: %s" % [command, result[1]])


func test_the_vocabulary_is_the_one_decided_in_132() -> void:
	var tags: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TAGS))
	assert_eq(tags["tally_threshold"], 3.0)
	var expected := {"keep": "approve", "reroll": "reroll", "reprompt": "reprompt", "drop": "drop"}
	for defect in ["leans", "oval", "holes", "streaks", "smear", "fragments"]:
		expected["cleanup:" + defect] = "tally"
	var actions := {}
	for name: String in tags["tags"]:
		actions[name] = tags["tags"][name]["action"]
		assert_eq(tags["tags"][name]["note_required"], name == "reprompt", "only reprompt needs a note: " + name)
	assert_eq(actions, expected)


func test_keep_approves_the_asset_in_the_manifest() -> void:
	_verdicts({"two_images/brass_lantern_1": _verdict("keep", "", [LANTERN % [1, ".glb"]])})
	var result: Variant = _queue(["apply-reviews"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	var assets: Dictionary = _read_json("tools/asset_manifest.json")["assets"]
	for suffix in SUFFIXES:
		assert_eq(assets[LANTERN % [1, suffix]]["status"], "approved",
			"brass_lantern_1%s, found by its provenance, is approved with the model" % suffix)
	assert_eq(assets[LANTERN % [2, ".glb"]]["status"], "draft", "the other variant is untouched")
	var verdict: Dictionary = _read_json("tools/asset_reviews.json")["verdicts"]["two_images/brass_lantern_1"]
	assert_true(verdict.has("applied"), "the verdict is marked applied")
	var again: Variant = _queue(["apply-reviews"])
	assert_string_contains(again[1], "no verdicts to apply")


func test_reroll_queues_the_same_entry_with_an_unused_seed() -> void:
	# A later batch already used seeds 5000 to 5002 for the same id.
	var later: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TWO_IMAGES))
	later["batch"] = "later_01"
	later["assets"][0]["seed"] = 5000
	later["assets"][0]["variants"] = 3
	_write_json("asset_batches/later_01.json", later)
	_verdicts({"two_images/brass_lantern_1": _verdict("reroll", "the handle is bent")})
	var result: Variant = _queue(["apply-reviews"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	var requests: Array = _read_json("asset_batches/queue.json")["requests"]
	assert_eq(requests.size(), 1, str(requests))
	var request: Dictionary = requests[0]
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TWO_IMAGES))["assets"][0]
	for key: String in original:
		if key != "seed":
			assert_eq(request[key], original[key], "the reroll keeps the entry's %s" % key)
	assert_eq(request["seed"], 5003.0, "the new seed is past every seed used for brass_lantern so far")
	assert_eq(request["reason"], "reroll")
	assert_eq(request["source"], "two_images/brass_lantern_1")
	assert_eq(request["replaces"], "two_images/brass_lantern")
	assert_eq(request["review_note"], "the handle is bent")
	assert_false(request.has("needs_prompt"), "a reroll is ready as it is")


func test_drop_removes_the_files_and_manifest_entries() -> void:
	_verdicts({"two_images/brass_lantern_2": _verdict("drop")})
	var result: Variant = _queue(["apply-reviews"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	var assets: Dictionary = _read_json("tools/asset_manifest.json")["assets"]
	for suffix in SUFFIXES:
		var dropped: String = LANTERN % [2, suffix]
		assert_false(assets.has(dropped), "%s left the manifest" % dropped)
		assert_false(FileAccess.file_exists(_path(dropped.trim_prefix("res://"))), "%s is removed" % dropped)
		assert_false(FileAccess.file_exists(_path(dropped.trim_prefix("res://") + ".import")), "and its .import")
		var kept: String = LANTERN % [1, suffix]
		assert_true(assets.has(kept), "%s stays" % kept)
		assert_true(FileAccess.file_exists(_path(kept.trim_prefix("res://"))))
	assert_eq(_read_json("asset_batches/queue.json")["requests"], [], "a drop queues nothing")


## Makes variants 1, 2 and 20 of the lantern detailed props
## (tools/blender/build_detailed_props.py): materials of their own, which the
## manifest lists as hand-made, and which each .glb's import file names.
func _detail_the_lanterns() -> void:
	var manifest: Dictionary = _read_json("tools/asset_manifest.json")
	manifest.hand_made = ["res://assets/generated/LICENSE.txt"]
	for n: int in [1, 2, 20]:
		var glb: String = LANTERN % [n, ".glb"]
		manifest.assets[glb] = {"tool": "res://tools/blender/build_detailed_props.py", "status": "draft",
			"batch": "two_images", "id": "brass_lantern", "variant": n, "image_sha256": "ab".repeat(32)}
		_write(glb.trim_prefix("res://"), "")
		var used := PackedStringArray()
		for suffix in MATERIALS:
			var material: String = LANTERN % [n, suffix]
			_write(material.trim_prefix("res://"), "[gd_resource type=\"ShaderMaterial\" format=3 uid=\"uid://lamp%d%s\"]\n"
				% [n, "glass" if suffix == MATERIALS[1] else ""])
			manifest.hand_made.append(material)
			used.append("\"use_external/path\": \"%s\"" % material)
		_write(glb.trim_prefix("res://") + ".import", "\n".join(used))
	_write_json("tools/asset_manifest.json", manifest)


func _assert_material(n: int, suffix: String, stays: bool) -> void:
	var material: String = LANTERN % [n, suffix]
	var listed: Array = _read_json("tools/asset_manifest.json")["hand_made"]
	assert_eq(FileAccess.file_exists(_path(material.trim_prefix("res://"))), stays, "%s is there" % material)
	assert_eq(listed.has(material), stays, "%s is in the manifest" % material)


func test_drop_removes_a_detailed_props_own_materials() -> void:
	_detail_the_lanterns()
	_verdicts({"two_images/brass_lantern_2": _verdict("drop")})
	var before := _snapshot()
	var dry: Variant = _queue(["apply-reviews", "--dry-run"])
	if dry == null:
		pending("python3 is not available")
		return
	assert_eq(dry[0], 0, dry[1])
	for suffix in MATERIALS:
		assert_string_contains(dry[1], "removes the material " + LANTERN % [2, suffix])
	assert_eq(_snapshot(), before, "--dry-run changes no file")
	var result: Variant = _queue(["apply-reviews"])
	assert_eq(result[0], 0, result[1])
	for suffix in MATERIALS:
		_assert_material(2, suffix, false)
		_assert_material(1, suffix, true)
		_assert_material(20, suffix, true)
	assert_has(_read_json("tools/asset_manifest.json")["hand_made"], "res://assets/generated/LICENSE.txt")


func test_drop_keeps_a_material_that_something_else_uses() -> void:
	_detail_the_lanterns()
	_write("scenes/lamp.tscn", "[ext_resource type=\"Material\" path=\"%s\" id=\"1\"]" % (LANTERN % [2, ".tres"]))
	_write("scripts/lamp.gd", "const GLASS := preload(\"uid://lamp1glass\")")
	# Neither of these uses one: a longer name, and a folder Godot ignores.
	_write("scenes/other.tscn", "path=\"%s\" uid=\"uid://lamp20glass\"" % (LANTERN % [20, "_glass.tres"]))
	_write("raw/.gdignore", "")
	_write("raw/lamp.tscn", "path=\"%s\"" % (LANTERN % [2, "_glass.tres"]))
	_verdicts({"two_images/brass_lantern_1": _verdict("drop"), "two_images/brass_lantern_2": _verdict("drop")})
	var result: Variant = _queue(["apply-reviews"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "keeps the material %s, used by res://scenes/lamp.tscn" % (LANTERN % [2, ".tres"]))
	assert_string_contains(result[1], "keeps the material %s, used by res://scripts/lamp.gd" % (LANTERN % [1, "_glass.tres"]))
	_assert_material(2, ".tres", true)
	_assert_material(1, "_glass.tres", true)
	_assert_material(2, "_glass.tres", false)
	_assert_material(1, ".tres", false)


func test_a_cleanup_tag_counts_and_queues_a_reroll() -> void:
	_verdicts({"two_images/brass_lantern_2": _verdict("cleanup:streaks")})
	var result: Variant = _queue(["apply-reviews"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "cleanup:streaks: 1 of 3 so far")
	var requests: Array = _read_json("asset_batches/queue.json")["requests"]
	assert_eq(requests.size(), 1)
	assert_eq(requests[0]["reason"], "reroll")
	assert_eq(requests[0]["seed"], 4202.0)


func test_tally_reports_a_tag_once_it_reaches_the_threshold() -> void:
	var verdicts := {
		"two_images/brass_lantern_1": _verdict("cleanup:streaks"),
		"two_images/brass_lantern_2": _verdict("cleanup:streaks"),
		"props_01/crate_1": _verdict("cleanup:leans"),
	}
	_verdicts(verdicts)
	var two: Variant = _queue(["tally"])
	if two == null:
		pending("python3 is not available")
		return
	assert_eq(two[0], 0, two[1])
	assert_string_contains(two[1], "cleanup:streaks: 2 (")
	assert_string_contains(two[1], "to file: none")

	verdicts["props_01/crate_2"] = _verdict("cleanup:streaks")
	_verdicts(verdicts)
	var three: Variant = _queue(["tally"])
	assert_eq(three[0], 0, three[1])
	assert_string_contains(three[1], "cleanup:streaks: 3, at or over the threshold: file a pipeline issue")
	assert_string_contains(three[1], "cleanup:leans: 1 (")
	assert_string_contains(three[1], "to file: cleanup:streaks\n")

	# The threshold is review_tags.json's, not the code's.
	var tags: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TAGS))
	tags["tally_threshold"] = 1
	# Not the repo's filed issues: this test files its own. (JSON reads them
	# back as floats, which the copy would then write as 163.0.)
	for tag: String in tags["tags"]:
		tags["tags"][tag].erase("issue")
	tags["tags"]["cleanup:streaks"]["issue"] = 200
	_write_json("review_tags.json", tags)
	var low: Variant = _queue(["tally", "--tags", _path("review_tags.json")])
	assert_eq(low[0], 0, low[1])
	assert_string_contains(low[1], "cleanup:streaks: 3, at or over the threshold; filed as #200")
	assert_string_contains(low[1], "to file: cleanup:leans\n")


func test_session_writes_a_batch_the_pipeline_accepts() -> void:
	_requests([_stool()])
	_verdicts({"two_images/brass_lantern_1": _verdict("reroll")})
	var applied: Variant = _queue(["apply-reviews"])
	if applied == null:
		pending("python3 is not available")
		return
	assert_eq(applied[0], 0, applied[1])
	var result: Variant = _queue(["session", "queue_01"])
	assert_eq(result[0], 0, result[1])
	var batch_path := _path("asset_batches/queue_01.json")
	assert_true(FileAccess.file_exists(batch_path), result[1])
	var generate := []
	var code := OS.execute("python3", PackedStringArray(["-I", ProjectSettings.globalize_path(GENERATE), batch_path,
		"--out", _path("runs"), "--dry-run"]), generate, true)
	assert_eq(code, 0, "generate_images.py accepts the session's batch: %s" % "".join(generate))
	assert_string_contains("".join(generate), "batch queue_01: 2 assets (2 prop), 4 images")
	var batch: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(batch_path))
	for asset: Dictionary in batch["assets"]:
		for key in ["reason", "source", "replaces", "session"]:
			assert_false(asset.has(key), "the batch holds batch entries only, not %s" % key)
	for request: Dictionary in _read_json("asset_batches/queue.json")["requests"]:
		assert_eq(request.get("session"), "queue_01", "%s is marked taken" % request["id"])
	var again: Variant = _queue(["session", "queue_02"])
	assert_eq(again[0], 1, "nothing is left to make: " + again[1])
	assert_false(FileAccess.file_exists(_path("asset_batches/queue_02.json")))
	var taken: Variant = _queue(["session", "queue_01"])
	assert_ne(taken[0], 0, "a session never overwrites a batch")


func test_session_refuses_while_a_reprompt_has_no_new_prompt() -> void:
	_requests([_stool()])
	_verdicts({"two_images/brass_lantern_1": _verdict("reprompt", "the lantern should hang from a hook")})
	var applied: Variant = _queue(["apply-reviews"])
	if applied == null:
		pending("python3 is not available")
		return
	assert_eq(applied[0], 0, applied[1])
	var refused: Variant = _queue(["session", "queue_01"])
	assert_eq(refused[0], 1, refused[1])
	assert_string_contains(refused[1], "a reprompt still needs a new prompt")
	assert_string_contains(refused[1], "the lantern should hang from a hook")
	assert_false(FileAccess.file_exists(_path("asset_batches/queue_01.json")), "no batch is written")
	var listed: Variant = _queue(["list"])
	assert_string_contains(listed[1], "queue: 1 ready, 1 need a new prompt, 0 taken")

	# Claude rewrites the prompt, editing the queue as text (Godot's JSON
	# would write the seeds as 4202.0, which no batch accepts).
	var old_prompt: String = JSON.parse_string(FileAccess.get_file_as_string(TWO_IMAGES))["assets"][0]["prompt"]
	var text := FileAccess.get_file_as_string(_path("asset_batches/queue.json"))
	assert_string_contains(text, ", \"needs_prompt\": true")
	text = text.replace(old_prompt, "brass ship's lantern hanging from an iron hook")
	_write("asset_batches/queue.json", text.replace(", \"needs_prompt\": true", ""))
	var made: Variant = _queue(["session", "queue_01"])
	assert_eq(made[0], 0, made[1])
	assert_string_contains(FileAccess.get_file_as_string(_path("asset_batches/queue_01.json")), "an iron hook")


func test_an_asset_waiting_in_the_queue_is_not_queued_twice() -> void:
	_verdicts({"two_images/brass_lantern_1": _verdict("reroll")})
	var first: Variant = _queue(["apply-reviews"])
	if first == null:
		pending("python3 is not available")
		return
	assert_eq(first[0], 0, first[1])
	# A later run: the other variant needs a new prompt.
	var verdicts: Dictionary = _read_json("tools/asset_reviews.json")["verdicts"]
	verdicts["two_images/brass_lantern_2"] = _verdict("reprompt", "make it taller")
	_verdicts(verdicts)
	var second: Variant = _queue(["apply-reviews"])
	assert_eq(second[0], 0, second[1])
	assert_string_contains(second[1], "already queued; now a reprompt")
	var requests: Array = _read_json("asset_batches/queue.json")["requests"]
	assert_eq(requests.size(), 1, "one request makes the asset again: %s" % [requests])
	assert_eq(requests[0]["reason"], "reprompt", "the waiting reroll became a reprompt")
	assert_eq(requests[0]["needs_prompt"], true)
	assert_eq(requests[0]["review_note"], "make it taller")


## The owner changes a cleanup:<defect> verdict to keep or drop after
## apply-reviews queued its reroll (#148): apply-reviews withdraws the
## waiting reroll, and says which.
func test_a_later_keep_or_drop_withdraws_the_waiting_reroll() -> void:
	for tag in ["keep", "drop"]:
		before_each()
		var key := "two_images/brass_lantern_1"
		_verdicts({key: _verdict("cleanup:fragments")})
		var first: Variant = _queue(["apply-reviews"])
		if first == null:
			pending("python3 is not available")
			return
		assert_eq(first[0], 0, first[1])
		assert_eq(_read_json("asset_batches/queue.json")["requests"].size(), 1, "the reroll waits")
		var verdicts: Dictionary = _read_json("tools/asset_reviews.json")["verdicts"]
		var old: Dictionary = verdicts[key]
		verdicts[key] = _verdict(tag, "", [LANTERN % [1, ".glb"]])
		verdicts[key]["previous"] = [old]
		_verdicts(verdicts)
		var dry: Variant = _queue(["apply-reviews", "--dry-run"])
		assert_eq(dry[0], 0, dry[1])
		assert_string_contains(dry[1], "withdraws brass_lantern")
		assert_eq(_read_json("asset_batches/queue.json")["requests"].size(), 1, "a dry run withdraws nothing")
		var second: Variant = _queue(["apply-reviews"])
		assert_eq(second[0], 0, second[1])
		assert_string_contains(second[1], "%s: %s: withdraws brass_lantern (prop, 2 variants from seed 4202): "
			% [key, tag] + "reroll of two_images/brass_lantern, from %s" % key)
		assert_eq(_read_json("asset_batches/queue.json")["requests"], [], "%s: the reroll is withdrawn" % tag)


## A keep withdraws only a waiting request: one a session took stays.
func test_a_keep_leaves_a_taken_request_alone() -> void:
	var taken := {"id": "brass_lantern", "kind": "prop", "prompt": "a brass lantern", "style": "painterly_v5",
		"framing": "prop_3q", "variants": 2, "seed": 4202, "reason": "reroll",
		"source": "two_images/brass_lantern_1", "replaces": "two_images/brass_lantern", "session": "queue_01"}
	_requests([taken])
	_verdicts({"two_images/brass_lantern_1": _verdict("keep", "", [LANTERN % [1, ".glb"]])})
	var result: Variant = _queue(["apply-reviews"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	assert_false(result[1].contains("withdraws"), result[1])
	assert_eq(_read_json("asset_batches/queue.json")["requests"].size(), 1, "the taken request stays")


## Two variants of one asset: dropping one doesn't withdraw the reroll the
## other still asks for.
func test_a_drop_leaves_a_reroll_another_variant_asks_for() -> void:
	_verdicts({"two_images/brass_lantern_2": _verdict("reroll", "the handle is bent")})
	var first: Variant = _queue(["apply-reviews"])
	if first == null:
		pending("python3 is not available")
		return
	assert_eq(first[0], 0, first[1])
	var verdicts: Dictionary = _read_json("tools/asset_reviews.json")["verdicts"]
	verdicts["two_images/brass_lantern_1"] = _verdict("drop")
	_verdicts(verdicts)
	var second: Variant = _queue(["apply-reviews"])
	assert_eq(second[0], 0, second[1])
	assert_string_contains(second[1], "still asks for it")
	assert_string_contains(second[1], "two_images/brass_lantern_2")
	assert_eq(_read_json("asset_batches/queue.json")["requests"].size(), 1, "the reroll still waits")


func test_add_queues_requests_from_flags_and_from_a_batch_file() -> void:
	var flags: Variant = _queue(["add", "--source", "#140", "--id", "oak_stool", "--kind", "prop", "--prompt",
		"three-legged oak stool", "--style", "painterly_v5", "--framing", "prop_3q", "--variants", "2"])
	if flags == null:
		pending("python3 is not available")
		return
	assert_eq(flags[0], 0, flags[1])
	_write("extra.json", FileAccess.get_file_as_string(TWO_IMAGES))
	var file: Variant = _queue(["add", _path("extra.json"), "--source", "#141"])
	assert_eq(file[0], 0, file[1])
	var requests: Array = _read_json("asset_batches/queue.json")["requests"]
	assert_eq(requests.size(), 2)
	assert_eq(requests[0]["source"], "#140")
	assert_eq(requests[0]["seed"], 1000.0, "a new id with no seed starts at 1000")
	assert_eq(requests[1]["id"], "brass_lantern")
	assert_eq(requests[1]["seed"], 4200.0, "a request that names its seed keeps it")
	assert_eq(requests[1]["reason"], "new")
	var reroll: Variant = _queue(["add", "--replaces", "two_images/brass_lantern", "--source", "#142"])
	assert_ne(reroll[0], 0, "a waiting request already has the id brass_lantern: " + reroll[1])


func test_add_replaces_with_a_prompt_queues_a_ready_reprompt_from_the_entry() -> void:
	# #154: one step, no hand edit of the queue.
	var result: Variant = _queue(["add", "--source", "#154", "--replaces", "two_images/brass_lantern", "--prompt",
		"brass ship's lantern hanging from an iron hook", "--variants", "3", "--review-note", "no hook"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	var requests: Array = _read_json("asset_batches/queue.json")["requests"]
	assert_eq(requests.size(), 1, str(requests))
	var request: Dictionary = requests[0]
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TWO_IMAGES))["assets"][0]
	for key: String in original:
		if not key in ["seed", "prompt", "variants"]:
			assert_eq(request[key], original[key], "the reprompt keeps the entry's %s" % key)
	assert_eq(request["prompt"], "brass ship's lantern hanging from an iron hook")
	assert_eq(request["variants"], 3.0, "--variants replaces the entry's count")
	assert_eq(request["seed"], 4202.0, "a seed past the entry's")
	assert_eq(request["reason"], "reprompt", "--prompt makes it a reprompt")
	assert_eq(request["replaces"], "two_images/brass_lantern")
	assert_eq(request["review_note"], "no hook")
	assert_false(request.has("needs_prompt"), "a reprompt given its prompt is ready")
	assert_string_contains(_queue(["list"])[1], "queue: 1 ready, 0 need a new prompt")
	var made: Variant = _queue(["session", "queue_01"])
	assert_eq(made[0], 0, made[1])


func test_add_replaces_with_a_prompt_readies_a_waiting_reroll() -> void:
	var reroll: Variant = _queue(["add", "--source", "#154", "--replaces", "two_images/brass_lantern"])
	if reroll == null:
		pending("python3 is not available")
		return
	assert_eq(reroll[0], 0, reroll[1])
	var prompt: Variant = _queue(["add", "--source", "#154", "--replaces", "two_images/brass_lantern", "--prompt",
		"tall brass lantern"])
	assert_eq(prompt[0], 0, prompt[1])
	assert_string_contains(prompt[1], "now a reprompt; its prompt replaced")
	var requests: Array = _read_json("asset_batches/queue.json")["requests"]
	assert_eq(requests.size(), 1, "one request makes the asset again: %s" % [requests])
	assert_eq(requests[0]["reason"], "reprompt")
	assert_eq(requests[0]["prompt"], "tall brass lantern")
	assert_false(requests[0].has("needs_prompt"), "ready at once")


func test_add_replaces_without_a_prompt_still_waits_for_one() -> void:
	var result: Variant = _queue(["add", "--source", "#154", "--replaces", "two_images/brass_lantern", "--reason",
		"reprompt", "--variants", "6"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	var request: Dictionary = _read_json("asset_batches/queue.json")["requests"][0]
	assert_eq(request["needs_prompt"], true)
	assert_eq(request["variants"], 6.0, "--variants is used, not dropped")


func test_add_refuses_a_flag_it_would_not_use() -> void:
	var lantern := ["add", "--source", "#154", "--replaces", "two_images/brass_lantern"]
	_assert_rejected(lantern + ["--reason", "reroll", "--prompt", "x"], "a reroll keeps the prompt")
	_assert_rejected(lantern + ["--id", "oak_stool"], "--id is not used with --replaces")
	_write("extra.json", FileAccess.get_file_as_string(TWO_IMAGES))
	_assert_rejected(["add", _path("extra.json"), "--source", "#154", "--variants", "2"],
		"--variants: not used with a file")
	_assert_rejected(["add", "--source", "#154", "--id", "oak_stool", "--review-note", "x"],
		"--review-note is only for --replaces")


## Runs [command] on the scratch project; asserts it fails with status 2,
## naming [message], and changes no file.
func _assert_rejected(command: Array, message: String) -> void:
	var before := _snapshot()
	var result: Variant = _queue(command)
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 2, "%s is rejected: %s" % [command, result[1]])
	assert_string_contains(result[1], message)
	assert_string_contains(result[1], "nothing was done")
	assert_eq(_snapshot(), before, "a rejected run changes no file")


func test_an_unknown_tag_is_rejected() -> void:
	_verdicts({"two_images/brass_lantern_1": _verdict("meh")})
	_assert_rejected(["apply-reviews"], "unknown tag \"meh\"")
	_assert_rejected(["list"], "unknown tag \"meh\"")


func test_a_reprompt_without_a_note_is_rejected() -> void:
	_verdicts({"two_images/brass_lantern_1": _verdict("reprompt", "  ")})
	_assert_rejected(["apply-reviews"], "a \"reprompt\" verdict needs a note")


func test_a_request_that_is_not_a_valid_batch_entry_is_rejected() -> void:
	_requests([_stool({"kind": "spaceship"})])
	_assert_rejected(["session", "queue_01"], "not a valid batch entry: unknown kind \"spaceship\"")
	_requests([_stool({"variants": 0})])
	_assert_rejected(["list"], "not a valid batch entry: \"variants\" 0")
	_requests([_stool({"reason": "reroll"})])
	_assert_rejected(["list"], "a reroll needs \"replaces\"")


## A retired kind or framing (#232; the hair and beard busts) stays valid in
## the records that name it, a taken request among them, but no new request
## may name one: not added, not queued again from a verdict, not waiting
## for a session.
func test_a_retired_kind_is_kept_in_a_taken_request_and_refused_in_a_new_one() -> void:
	var beard := {"id": "beard_full", "kind": "beard", "prompt": "a full beard", "style": "painterly_v5",
		"framing": "hair_on_mannequin_3q", "variants": 1, "seed": 2000}
	_write_json("asset_batches/busts_01.json", {"batch": "busts_01", "description": "", "assets": [beard]})
	var taken := beard.duplicate()
	taken.merge({"reason": "new", "source": "#43", "session": "busts_01"})
	_requests([taken])
	var listed: Variant = _queue(["list", "--all"])
	if listed == null:
		pending("python3 is not available")
		return
	assert_eq(listed[0], 0, "a taken request may name a retired kind: %s" % listed[1])
	assert_string_contains(listed[1], "taken by busts_01: beard_full (beard")

	_assert_rejected(["add", "--source", "#232", "--id", "beard_goatee", "--kind", "beard", "--prompt", "a goatee",
		"--style", "painterly_v5", "--framing", "hair_on_mannequin_3q", "--variants", "1"],
		"not a valid batch entry: the kind \"beard\" is retired")
	_assert_rejected(["add", "--source", "#232", "--id", "beard_goatee", "--kind", "beard", "--prompt", "a goatee",
		"--style", "painterly_v5", "--framing", "hair_on_mannequin_3q", "--variants", "1"],
		"the framing preset \"hair_on_mannequin_3q\" is retired")
	_assert_rejected(["add", "--source", "#232", "--replaces", "busts_01/beard_full"],
		"busts_01/beard_full: not a valid batch entry: the kind \"beard\" is retired")
	_verdicts({"busts_01/beard_full_1": _verdict("reroll")})
	_assert_rejected(["apply-reviews"], "the kind \"beard\" is retired")

	_verdicts({})
	var waiting := beard.duplicate()
	waiting.merge({"seed": 2001, "reason": "new", "source": "#43"})
	_requests([taken, waiting])
	_assert_rejected(["session", "busts_02"], "requests[1] (beard_full): not a valid batch entry: the kind "
		+ "\"beard\" is retired")
	assert_false(FileAccess.file_exists(_path("asset_batches/busts_02.json")), "no batch of a retired kind is made")


func test_a_duplicate_id_in_the_queue_is_rejected() -> void:
	_requests([_stool(), _stool({"seed": 200})])
	_assert_rejected(["list"], "the id \"oak_stool\" is used twice among the waiting requests")
	# The same id in a past session and waiting again is two batches, not a duplicate.
	_requests([_stool({"session": "queue_01"}), _stool({"seed": 200})])
	var result: Variant = _queue(["list"])
	assert_eq(result[0], 0, result[1])


func test_dry_run_changes_no_file() -> void:
	_requests([_stool()])
	_verdicts({
		"two_images/brass_lantern_1": _verdict("keep"),
		"two_images/brass_lantern_2": _verdict("drop"),
		"later_01/oak_bench_1": _verdict("cleanup:holes"),
	})
	var before := _snapshot()
	var commands := [
		["apply-reviews", "--dry-run"],
		["session", "queue_01", "--dry-run"],
		["add", "--dry-run", "--source", "#140", "--replaces", "two_images/brass_lantern"],
		["add", "--dry-run", "--source", "#140", "--id", "pine_stool", "--kind", "prop", "--prompt", "pine stool",
			"--style", "painterly_v5", "--framing", "prop_3q", "--variants", "1"],
		["tally", "--dry-run"],
		["list", "--dry-run"],
	]
	for command: Array in commands:
		var result: Variant = _queue(command)
		if result == null:
			pending("python3 is not available")
			return
		# The cleanup verdict names a batch that isn't there: apply-reviews
		# fails on it, and must still write nothing.
		if command[0] != "apply-reviews":
			assert_eq(result[0], 0, "%s: %s" % [command, result[1]])
		assert_eq(_snapshot(), before, "%s changes no file" % [command])
	var dry: Variant = _queue(["apply-reviews", "--dry-run"])
	assert_string_contains(dry[1], "no batch later_01")
	# Without the verdict that can't be carried out, the dry run passes, and
	# still writes nothing.
	_verdicts({"two_images/brass_lantern_1": _verdict("keep"), "two_images/brass_lantern_2": _verdict("drop")})
	before = _snapshot()
	var passes: Variant = _queue(["apply-reviews", "--dry-run"])
	assert_eq(passes[0], 0, passes[1])
	assert_string_contains(passes[1], "dry run")
	assert_eq(_snapshot(), before, "apply-reviews --dry-run changes no file")

extends GutTest
## Claude's culling (docs/ASSET_PIPELINE.md, "Culling criteria"; #136):
## cull.py applies the cull log Claude writes, on a scratch batch directory
## with sample PNGs. It moves exactly the dropped images to culled/ (and a
## kept one back), refuses a log that misses an image or has an entry
## without a reason (moving nothing), warns on an asset with none kept, and
## changes nothing with --dry-run. contact_sheet.py shows each verdict and
## its reason, with the dropped images dimmed.

const CULL := "res://tools/asset_pipeline/cull.py"
const SHEET := "res://tools/asset_pipeline/contact_sheet.py"
const SCRATCH := "user://test_asset_cull_scratch/"
## Two assets of two variants: the batch's images, in order.
const STEMS: Array[String] = ["cull_crate_1", "cull_crate_2", "cull_jar_1", "cull_jar_2"]
const BATCH := {
	"batch": "cull_check",
	"description": "A scratch batch for tests/assets/test_asset_cull.gd.",
	"assets": [
		{"id": "cull_crate", "kind": "prop", "prompt": "wooden crate with iron corner plates",
			"style": "painterly_v5", "framing": "prop_3q", "variants": 2, "seed": 100},
		{"id": "cull_jar", "kind": "vessel", "prompt": "clay jar with a cork stopper",
			"style": "painterly_v5", "framing": "prop_3q", "variants": 2, "seed": 200},
	],
}


func before_each() -> void:
	if OS.get_name() == "Windows":
		pending("the pipeline runs on Linux")
		return
	_clear()
	_write(_batch_path(), JSON.stringify(BATCH, "\t"))
	for stem: String in STEMS:
		_write(_run_dir().path_join(stem + ".png"), "png " + stem)


func after_each() -> void:
	_clear()


func _clear() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _batch_path() -> String:
	return _scratch("cull_check.json")


func _run_dir() -> String:
	return _scratch("runs/cull_check")


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## Writes the cull log: [verdicts] maps a stem to [verdict, reason].
func _log(verdicts: Dictionary) -> void:
	var images := {}
	for stem: String in verdicts:
		images[stem] = {"verdict": verdicts[stem][0], "reason": verdicts[stem][1]}
	_write(_run_dir().path_join("cull.json"), JSON.stringify({"batch": "cull_check", "images": images}, "\t"))


## Runs python3 on a script with the scratch batch; returns [exit code,
## combined output], or null when there is no python3.
func _python(script: String, extra: Array = []) -> Variant:
	var argv := PackedStringArray(["-I", ProjectSettings.globalize_path(script), _batch_path(),
		"--out", _scratch("runs")])
	for arg: String in extra:
		argv.append(arg)
	var output := []
	var code := OS.execute("python3", argv, output, true)
	if code == -1 or code == 127:
		return null
	return [code, "".join(output)]


## Which stems are in the batch's directory, and which in culled/.
func _layout() -> Dictionary:
	var here: Array[String] = []
	var culled: Array[String] = []
	for stem: String in STEMS:
		if FileAccess.file_exists(_run_dir().path_join(stem + ".png")):
			here.append(stem)
		if FileAccess.file_exists(_run_dir().path_join("culled/" + stem + ".png")):
			culled.append(stem)
	return {"here": here, "culled": culled}


func _a_good_log() -> Dictionary:
	return {
		"cull_crate_1": ["kept", "best of two: whole, centred, plain background"],
		"cull_crate_2": ["dropped", "perspective: seen from close, its sides converge"],
		"cull_jar_1": ["dropped", "background: text in the corner"],
		"cull_jar_2": ["kept", "whole, the framing's angle"],
	}


func test_it_moves_exactly_the_dropped_images_to_culled() -> void:
	_log(_a_good_log())
	var result: Variant = _python(CULL)
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "2 kept, 2 dropped, of 4")
	assert_string_contains(result[1], "moved 2 images")
	assert_false(String(result[1]).contains("warning"), result[1])
	assert_eq(_layout(), {"here": ["cull_crate_1", "cull_jar_2"], "culled": ["cull_crate_2", "cull_jar_1"]})
	assert_eq(FileAccess.get_file_as_string(_run_dir().path_join("culled/cull_jar_1.png")), "png cull_jar_1",
		"the dropped image is moved, not rewritten")

	var again: Variant = _python(CULL)
	assert_eq(again[0], 0, again[1])
	assert_string_contains(again[1], "moved 0 images", "applying the same log again moves nothing")

	var changed := _a_good_log()
	changed["cull_jar_1"] = ["kept", "audit: the text is a maker's mark on the jar"]
	_log(changed)
	var back: Variant = _python(CULL)
	assert_eq(back[0], 0, back[1])
	assert_eq(_layout(), {"here": ["cull_crate_1", "cull_jar_1", "cull_jar_2"], "culled": ["cull_crate_2"]},
		"a verdict changed to kept moves the image back")


func test_it_refuses_a_log_that_misses_an_image() -> void:
	var verdicts := _a_good_log()
	verdicts.erase("cull_jar_2")
	_log(verdicts)
	var result: Variant = _python(CULL)
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 2, result[1])
	assert_string_contains(result[1], "cull_jar_2: made, but not in the log")
	assert_string_contains(result[1], "nothing was moved")
	assert_eq(_layout()["here"], STEMS, "nothing is moved")


func test_it_refuses_an_entry_without_a_reason() -> void:
	var verdicts := _a_good_log()
	verdicts["cull_crate_2"] = ["dropped", "  "]
	_log(verdicts)
	var result: Variant = _python(CULL)
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 2, result[1])
	assert_string_contains(result[1], "cull_crate_2: no reason")
	assert_eq(_layout()["here"], STEMS, "nothing is moved")

	# A verdict that isn't kept or dropped, an image the batch didn't make,
	# and no log at all are refused too.
	verdicts = _a_good_log()
	verdicts["cull_crate_2"] = ["maybe", "unsure"]
	verdicts["cull_crate_3"] = ["kept", "fine"]
	_log(verdicts)
	result = _python(CULL)
	assert_eq(result[0], 2, result[1])
	assert_string_contains(result[1], "cull_crate_2: \"verdict\" is \"maybe\"")
	assert_string_contains(result[1], "cull_crate_3: not an image of the batch")
	DirAccess.remove_absolute(_run_dir().path_join("cull.json"))
	result = _python(CULL)
	assert_eq(result[0], 2, result[1])
	assert_string_contains(result[1], "no such file")
	assert_eq(_layout()["here"], STEMS, "nothing is moved")


func test_it_warns_on_an_asset_with_none_kept() -> void:
	var verdicts := _a_good_log()
	verdicts["cull_crate_1"] = ["dropped", "whole: the lid is cut off by the frame"]
	_log(verdicts)
	var result: Variant = _python(CULL)
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, "a warning does not stop it: %s" % result[1])
	assert_string_contains(result[1], "warning: cull_crate: no image kept")
	assert_false(String(result[1]).contains("warning: cull_jar"), result[1])
	assert_eq(_layout()["culled"], ["cull_crate_1", "cull_crate_2", "cull_jar_1"])


func test_dry_run_changes_nothing() -> void:
	_log(_a_good_log())
	var result: Variant = _python(CULL, ["--dry-run"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "drop cull_crate_2.png")
	assert_string_contains(result[1], "would move 2 images")
	assert_eq(_layout(), {"here": STEMS, "culled": [] as Array[String]})
	assert_false(DirAccess.dir_exists_absolute(_run_dir().path_join("culled")))


func test_the_contact_sheet_shows_the_verdicts_and_their_reasons() -> void:
	var verdicts := _a_good_log()
	verdicts["cull_jar_1"] = ["dropped", "background: <b>text</b> & a watermark"]
	_log(verdicts)
	var culled: Variant = _python(CULL)
	if culled == null:
		pending("python3 is not available")
		return
	assert_eq(culled[0], 0, culled[1])
	var result: Variant = _python(SHEET)
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "2 kept, 2 dropped (in culled/)")
	var html := FileAccess.get_file_as_string(_run_dir().path_join("contact_sheet.html"))
	assert_string_contains(html, "perspective: seen from close, its sides converge")
	assert_string_contains(html, "best of two: whole, centred, plain background")
	assert_string_contains(html, "background: &lt;b&gt;text&lt;/b&gt; &amp; a watermark", "reasons are escaped")
	assert_string_contains(html, "<figure class=\"dropped\"><a href=\"culled/cull_crate_2.png\">",
		"a dropped image is dimmed, shown from culled/")
	assert_string_contains(html, "<figure><a href=\"cull_crate_1.png\">", "a kept image is not dimmed")
	assert_eq(html.count("class=\"dropped\""), 2)

	var dry: Variant = _python(SHEET, ["--dry-run"])
	assert_string_contains(dry[1], "cull_crate_2.png  dropped: perspective: seen from close")
	assert_string_contains(dry[1], "cull_crate_1.png  kept: best of two")

	# A verdict the files don't match yet says so.
	verdicts["cull_crate_1"] = ["dropped", "angle: seen from the side"]
	_log(verdicts)
	var stale: Variant = _python(SHEET, ["--dry-run"])
	assert_string_contains(stale[1], "cull_crate_1.png  dropped (not applied: run cull.py)")

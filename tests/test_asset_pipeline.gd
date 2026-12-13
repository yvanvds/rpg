extends GutTest
## The AI asset pipeline's scripts (docs/ASSET_PIPELINE.md) validate a batch
## before they do anything: each one's --dry-run passes on the first batch,
## asset_batches/hair_01.json, and fails on a broken fixture, naming every
## mistake. The dry runs need only python3's standard library: no GPU, no
## Blender, no model. The real runs need a rented GPU and are not tested here.

const HAIR_01 := "res://asset_batches/hair_01.json"
const BROKEN := "res://tests/fixtures/asset_batches/broken_batch.json"
const SCRIPTS: Array[String] = [
	"res://tools/asset_pipeline/generate_images.py",
	"res://tools/asset_pipeline/contact_sheet.py",
	"res://tools/asset_pipeline/images_to_3d.py",
]
const CLEANUP := "res://tools/blender/cleanup_generated.py"
const SETUP := "res://tools/asset_pipeline/setup_instance.sh"
const OUT := "user://test_asset_pipeline/"

## The mistakes in the broken fixture, as the scripts name them.
const BROKEN_MESSAGES: Array[String] = [
	"the id \"fine_crate\" is used twice",
	"\"prompt\" names \"in the style of\"",
	"\"prompt\" names \"guild wars\"",
	"unknown kind \"spaceship\"",
	"missing \"seed\"",
	"\"variants\" 0 must be a whole number from 1 to 16",
	"unknown style block \"oil_painting\"",
	"framing preset \"hair_on_mannequin_3q\" is not for weapon",
	"the batch is not valid; nothing was done",
]


func before_each() -> void:
	if OS.get_name() == "Windows":
		pending("the pipeline runs on Linux")


## Runs python3 on a script; returns [exit code, combined output], or null
## when there is no python3.
func _python(script: String, args: Array) -> Variant:
	var argv := PackedStringArray(["-I", ProjectSettings.globalize_path(script)])
	for arg: String in args:
		argv.append(arg)
	var output := []
	var code := OS.execute("python3", argv, output, true)
	if code == -1 or code == 127:
		return null
	return [code, "".join(output)]


func _batch_args(batch: String, extra: Array = []) -> Array:
	return [ProjectSettings.globalize_path(batch), "--out", ProjectSettings.globalize_path(OUT), "--dry-run"] + extra


func test_every_script_dry_runs_hair_01() -> void:
	for script in SCRIPTS:
		var result: Variant = _python(script, _batch_args(HAIR_01))
		if result == null:
			pending("python3 is not available")
			return
		assert_eq(result[0], 0, "%s --dry-run passes on hair_01: %s" % [script, result[1]])
		assert_string_contains(result[1], "batch hair_01: 30 assets (20 hair, 10 beard), 120 images")
		assert_string_contains(result[1], "dry run")
	assert_false(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUT)), "a dry run writes nothing")


func test_cleanup_dry_runs_hair_01_without_blender() -> void:
	var result: Variant = _python(CLEANUP, ["--batch", ProjectSettings.globalize_path(HAIR_01),
		"--in", ProjectSettings.globalize_path(OUT), "--out", ProjectSettings.globalize_path(OUT), "--dry-run"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, "cleanup_generated.py --dry-run passes on hair_01: %s" % result[1])
	assert_string_contains(result[1], "batch hair_01: 30 assets (20 hair, 10 beard), 120 images")
	assert_string_contains(result[1], "dry run; nothing written")


func test_every_script_rejects_the_broken_batch_and_names_each_mistake() -> void:
	for script in SCRIPTS:
		var result: Variant = _python(script, _batch_args(BROKEN))
		if result == null:
			pending("python3 is not available")
			return
		assert_eq(result[0], 2, "%s --dry-run fails on the broken batch" % script)
		for message in BROKEN_MESSAGES:
			assert_string_contains(result[1], message)
	var cleanup: Variant = _python(CLEANUP, ["--batch", ProjectSettings.globalize_path(BROKEN), "--dry-run"])
	assert_eq(cleanup[0], 2, "cleanup_generated.py --dry-run fails on the broken batch")
	assert_string_contains(cleanup[1], "unknown kind \"spaceship\"")


func test_a_batch_must_be_named_after_its_file() -> void:
	# The fixture's name is right; a copy under another name is not.
	var dir := ProjectSettings.globalize_path("user://test_asset_pipeline_renamed/")
	DirAccess.make_dir_recursive_absolute(dir)
	var copy := dir.path_join("hair_02.json")
	var f := FileAccess.open(copy, FileAccess.WRITE)
	f.store_string(FileAccess.get_file_as_string(HAIR_01))
	f.close()
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-I",
		ProjectSettings.globalize_path(SCRIPTS[0]), copy, "--dry-run"]), output, true)
	DirAccess.remove_absolute(copy)
	DirAccess.remove_absolute(dir)
	if code == -1 or code == 127:
		pending("python3 is not available")
		return
	assert_eq(code, 2)
	assert_string_contains("".join(output), "it must be the file's name, \"hair_02\"")


func test_hair_01_is_the_batch_the_issue_asks_for() -> void:
	var batch: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HAIR_01))
	var kinds := {}
	for asset: Dictionary in batch["assets"]:
		kinds[asset["kind"]] = kinds.get(asset["kind"], 0) + 1
		assert_eq(asset["framing"], "hair_on_mannequin_3q", "%s uses the mannequin framing" % asset["id"])
	assert_eq(kinds, {"hair": 20, "beard": 10}, "about 20 hairstyles and about 10 beards (#42)")


func test_setup_instance_dry_run_installs_nothing_and_never_fetches_non_commercial_weights() -> void:
	var output := []
	var code := OS.execute("env", PackedStringArray(["WORK=" + ProjectSettings.globalize_path(OUT),
		ProjectSettings.globalize_path(SETUP), "--dry-run"]), output, true)
	assert_eq(code, 0, "".join(output))
	var text := "".join(output)
	assert_string_contains(text, "dry run; nothing installed")
	assert_string_contains(text, "TencentARC/Pixal3D@")
	assert_false(text.contains("briaai"), "RMBG-2.0 (non-commercial) is never fetched")
	assert_false(text.to_lower().contains("moge"), "MoGe-2 (non-commercial) is never fetched")
	assert_false(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUT)), "a dry run writes nothing")

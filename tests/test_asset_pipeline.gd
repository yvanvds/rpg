extends GutTest
## The AI asset pipeline's scripts (docs/ASSET_PIPELINE.md) validate a batch
## before they do anything: each one's --dry-run passes on the first batch,
## asset_batches/hair_01.json, and fails on a broken fixture, naming every
## mistake. The dry runs need only python3's standard library: no GPU, no
## Blender, no model. The real runs need a rented GPU and are not tested here;
## what can be tested without one is: setup_instance.sh's plan (the steps a
## rerun skips, the conda it picks, the extensions archive, the pinned fixes
## from the first paid run, #87), images_to_3d.py going on past a failed
## image (with --fake), and the RPG_ASSET_DATA setting. The style block and
## framings tested on the first GPU session (#90) are pinned word for word.

const HAIR_01 := "res://asset_batches/hair_01.json"
const BROKEN := "res://tests/fixtures/asset_batches/broken_batch.json"
const TWO_IMAGES := "res://tests/fixtures/asset_batches/two_images.json"
const FRAMING_CHECK := "res://tests/fixtures/asset_batches/framing_check.json"
const STYLES := "res://tools/asset_pipeline/styles.json"
const KINDS := "res://tools/asset_pipeline/kinds.json"
const BATCH_PY := "res://tools/asset_pipeline/batch.py"

## The texts tested on 2026-12-14 (#90), as the issue gives them.
const V5 := ("A 3D game asset for a high-fantasy world with a light touch of early industrial invention, "
	+ "painted by hand in a stylised realist look: believable, only lightly stylised proportions with a clear, "
	+ "readable silhouette; the object is made only of the materials its description names, and natural things "
	+ "stay entirely natural; crafted objects show rich, hand-crafted detail in whatever they are made of and "
	+ "honest signs of use, but are never rusty, filthy or decayed; surfaces painted with soft, visible brush "
	+ "strokes, painted-in highlights and shading and gentle colour variation; a rich, warm, natural palette with "
	+ "strong but not garish colour; matte finish, no photographic texture, no fine noise.")
const LIGHTING := ("Even, flat, shadowless studio lighting on a plain light grey background, with nothing else "
	+ "in the image, no ground shadow, no text and no watermark. Shot with a long lens, so there is very little "
	+ "perspective distortion.")
const GHOST_TEMPLATE := ("Exactly one %s, displayed as if worn by an invisible man: the garment keeps the full, "
	+ "rounded shape of a broad-shouldered male torso, but no body, mannequin, stand or hanger is visible. Seen "
	+ "in a three-quarter view from slightly in front, centred, the whole garment fully in the frame.")
const WEAPON_TEMPLATE := ("Exactly one %s, lying flat and shown whole in a straight side view, its length "
	+ "running horizontally across the image, centred, with no ground, grass or base under it.")
const PROP_TEMPLATE := ("Exactly one %s, shown whole and centred, seen in a three-quarter view from slightly "
	+ "above, with no ground, grass or base under it.")
const SCRIPTS: Array[String] = [
	"res://tools/asset_pipeline/generate_images.py",
	"res://tools/asset_pipeline/contact_sheet.py",
	"res://tools/asset_pipeline/images_to_3d.py",
]
const CLEANUP := "res://tools/blender/cleanup_generated.py"
const SETUP := "res://tools/asset_pipeline/setup_instance.sh"
const OUT := "user://test_asset_pipeline/"
## Scratch space for the tests that need files in place; removed after each.
const SCRATCH := "user://test_asset_pipeline_scratch/"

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
	"\"triangles\" 4 must be a whole number from 12 to 100000",
	"framing preset \"prop_3q\" is not for gear",
	"the batch is not valid; nothing was done",
]


func before_each() -> void:
	if OS.get_name() == "Windows":
		pending("the pipeline runs on Linux")


func after_each() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _write(path: String, text: String = "") -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## Runs setup_instance.sh with [env] (NAME=value strings) and [args]; returns
## [exit code, combined output].
func _setup(env: Array, args: Array = ["--dry-run"]) -> Array:
	var argv := PackedStringArray()
	for item: String in env:
		argv.append(item)
	argv.append(ProjectSettings.globalize_path(SETUP))
	for arg: String in args:
		argv.append(arg)
	var output := []
	var code := OS.execute("env", argv, output, true)
	return [code, "".join(output)]


## setup_instance.sh's value for a NAME="value" line, so the tests follow
## its pins.
func _setup_value(name: String) -> String:
	var regex := RegEx.create_from_string("(?m)^%s=\"([^\"]*)\"" % name)
	var found := regex.search(FileAccess.get_file_as_string(SETUP))
	assert_not_null(found, "setup_instance.sh sets %s" % name)
	return found.get_string(1) if found else ""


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
	# MoGe's code (MIT) is a Pixal3D requirement; its weights are never fetched.
	var models := 0
	for line in text.split("\n"):
		if line.contains("   model: "):
			models += 1
			assert_false(line.to_lower().contains("moge"), "MoGe-2 (non-commercial) is never fetched: " + line)
	assert_eq(models, 4, "the dry run lists the four models it downloads")
	assert_false(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(OUT)), "a dry run writes nothing")


func test_setup_instance_dry_run_skips_finished_steps_and_redoes_stale_ones() -> void:
	var work := _scratch("work")
	_write(work.path_join(".rpg_setup/trellis2"), _setup_value("TRELLIS2_COMMIT") + "\n")
	_write(work.path_join(".rpg_setup/pixal3d"), "an older Pixal3D\n")
	var result := _setup(["WORK=" + work])
	assert_eq(result[0], 0, result[1])
	var text: String = result[1]
	assert_string_contains(text, "skip: already done (delete %s to redo it)" % work.path_join(".rpg_setup/trellis2"))
	assert_false(text.contains("install_trellis2"), "the finished TRELLIS.2 step is skipped")
	assert_true(text.contains("install_pixal3d"), "a step whose marker is stale runs again")
	assert_true(text.contains("install_extensions"), "a step with no marker runs")
	assert_false(DirAccess.dir_exists_absolute(work.path_join("miniforge3")), "a dry run installs nothing")


func test_setup_instance_dry_run_prefers_a_miniforge_it_finds() -> void:
	var forge := _scratch("forge")
	_write(forge.path_join("bin/conda"), "#!/bin/sh\n")
	OS.execute("chmod", PackedStringArray(["+x", forge.path_join("bin/conda")]))
	var result := _setup(["WORK=" + _scratch("work"), "RPG_CONDA_DIRS=/nonexistent " + forge])
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "== conda: Miniforge at " + forge)


func test_setup_instance_dry_run_installs_miniforge_when_there_is_no_conda() -> void:
	var path := "/usr/bin:/bin"
	if OS.execute("env", PackedStringArray(["PATH=" + path, "sh", "-c", "command -v conda"])) == 0:
		pending("this machine has conda in %s" % path)
		return
	var work := _scratch("work")
	var result := _setup(["PATH=" + path, "WORK=" + work, "RPG_CONDA_DIRS=/nonexistent"])
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "installs Miniforge (conda-forge) at " + work.path_join("miniforge3"))
	assert_true(_setup_value("MINIFORGE_URL").contains("conda-forge/miniforge"),
		"it installs Miniforge, not Anaconda's Miniconda")


func test_setup_instance_dry_run_names_the_extensions_archive() -> void:
	var archive := _scratch("trellis2-ext-sm89.tar.zst")
	var result := _setup(["WORK=" + _scratch("work")], ["--dry-run", "--extensions-archive", archive])
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], archive)
	assert_string_contains(result[1], "built for sm_89")
	var bad := _setup(["WORK=" + _scratch("work")], ["--dry-run", "--extensions-archive", _scratch("ext.tar.zst")])
	assert_eq(bad[0], 1, "an archive whose name does not say its compute capability is refused")
	assert_string_contains(bad[1], "its name must end in -smNN.tar.zst")


func test_setup_instance_carries_the_fixes_from_the_first_paid_run() -> void:
	var result := _setup(["WORK=" + _scratch("work")])
	assert_eq(result[0], 0, result[1])
	var text: String = result[1]
	# Pixal3D's unpinned MoGe needs trimesh >= 4.11; its requirements pin 4.10.1.
	assert_string_contains(text, "MoGe %s" % _setup_value("MOGE_COMMIT").left(7))
	assert_string_contains(text, "trimesh==4.11.5")
	# flash-attn built with build isolation can't see torch.
	assert_string_contains(text, "built without build isolation")
	assert_true(FileAccess.get_file_as_string(SETUP).contains("--no-build-isolation; }"),
		"flash-attn's fallback build runs without build isolation")
	# BiRefNet's remote code needs einops.
	assert_string_contains(text, "einops==")
	# The models are compressed on the instance.
	assert_string_contains(text, "gltf-transform " + _setup_value("GLTF_TRANSFORM_VERSION"))


func test_images_to_3d_goes_on_past_a_failed_image_and_lists_it() -> void:
	var out := _scratch("runs")
	_write(out.path_join("two_images/brass_lantern_1.png"))
	_write(out.path_join("two_images/brass_lantern_2.png"))
	var args := [ProjectSettings.globalize_path(TWO_IMAGES), "--out", out, "--fake"]
	var result: Variant = _python(SCRIPTS[2], args + ["--fake-fail", "brass_lantern_1"])
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 1, "a failed image makes the run fail: %s" % result[1])
	assert_string_contains(result[1], "1 of 2 made")
	assert_string_contains(result[1], "1 failed")
	assert_string_contains(result[1], "brass_lantern_1: RuntimeError: fake failure")
	assert_false(FileAccess.file_exists(out.path_join("two_images/models/brass_lantern_1.glb")))
	assert_true(FileAccess.file_exists(out.path_join("two_images/models/brass_lantern_2.glb")),
		"the image after the failed one is still made")
	assert_true(FileAccess.file_exists(out.path_join("two_images/models_raw/brass_lantern_2.glb")),
		"the raw model is kept apart from the compressed one")

	var rerun: Variant = _python(SCRIPTS[2], args)
	assert_eq(rerun[0], 0, rerun[1])
	assert_string_contains(rerun[1], "1 to turn into models, 1 already done")
	assert_true(FileAccess.file_exists(out.path_join("two_images/models/brass_lantern_1.glb")),
		"a rerun makes only the image that failed")


func test_rpg_asset_data_sets_where_the_raw_outputs_go() -> void:
	var data := _scratch("data")
	for script in SCRIPTS:
		var output := []
		var code := OS.execute("env", PackedStringArray(["RPG_ASSET_DATA=" + data, "python3", "-I",
			ProjectSettings.globalize_path(script), ProjectSettings.globalize_path(TWO_IMAGES), "--dry-run"]),
			output, true)
		if code == 127:
			pending("python3 is not available")
			return
		assert_eq(code, 0, "".join(output))
		assert_true("".join(output).contains(data.path_join("two_images")), "%s writes under $RPG_ASSET_DATA" % script)
		var fallback := []
		OS.execute("env", PackedStringArray(["-u", "RPG_ASSET_DATA", "python3", "-I",
			ProjectSettings.globalize_path(script), ProjectSettings.globalize_path(TWO_IMAGES), "--dry-run"]),
			fallback, true)
		assert_true("".join(fallback).contains(ProjectSettings.globalize_path("res://asset_runs/two_images")),
			"%s defaults to asset_runs/ in the repo" % script)
	assert_false(DirAccess.dir_exists_absolute(data), "a dry run writes nothing")


func test_generate_images_dry_run_prints_the_full_v5_prompts() -> void:
	var result: Variant = _python(SCRIPTS[0], _batch_args(FRAMING_CHECK))
	if result == null:
		pending("python3 is not available")
		return
	assert_eq(result[0], 0, result[1])
	var text: String = result[1]
	var expected := {
		"linen_tunic": GHOST_TEMPLATE % "plain, loose linen tunic with short sleeves and a laced collar",
		"short_sword": WEAPON_TEMPLATE % "short steel sword with a leather-wrapped grip and a brass crossguard",
		"oak_stool": PROP_TEMPLATE % "three-legged oak stool",
	}
	for id: String in expected:
		var prompt: String = "  prompt: %s %s %s\n" % [expected[id], LIGHTING, V5]
		assert_string_contains(text, "\n%s (" % id)
		assert_string_contains(text, prompt)
	assert_false(text.contains("warning"), "the shipped style blocks name nothing concrete: " + text)


func test_styles_json_has_v5_and_the_ghost_framing_for_gear() -> void:
	var styles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(STYLES))
	assert_eq(styles["style_blocks"]["painterly_v5"]["text"], V5)
	assert_true(styles["style_blocks"].has("painterly_v1"), "v1 is kept for old batches")
	var framings: Dictionary = styles["framing_presets"]
	assert_eq(framings["gear_ghost_3q"]["kinds"], ["gear"])
	assert_false(framings["prop_3q"]["kinds"].has("gear"), "clothing is no longer framed as a prop")
	for name: String in framings:
		if name != "gear_ghost_3q":
			assert_false(framings[name]["kinds"].has("gear"), "only gear_ghost_3q is for gear, not %s" % name)
	for style: String in styles["style_blocks"]:
		assert_false(style.contains("weathered"), "condition is per instance in the material (#89), not a style")
	assert_true(String(styles["_comment"]).contains("never names a concrete thing"),
		"the rule learned in #90 is written down where style blocks are")


func test_hair_01_uses_painterly_v5() -> void:
	var batch: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HAIR_01))
	for asset: Dictionary in batch["assets"]:
		assert_eq(asset["style"], "painterly_v5", asset["id"])


## Runs batch.Config on [styles] (a styles.json's text) and the real
## kinds.json; returns [exit code, output], the warnings one per line.
func _config_warnings(styles: String) -> Variant:
	var path := _scratch("styles.json")
	_write(path, styles)
	var code := ("import sys; sys.path.insert(0, sys.argv[1]); import batch; "
		+ "print('\\n'.join(batch.Config(sys.argv[2], sys.argv[3]).warnings))")
	var output := []
	var exit := OS.execute("python3", PackedStringArray(["-I", "-c", code,
		ProjectSettings.globalize_path(BATCH_PY).get_base_dir(), path, ProjectSettings.globalize_path(KINDS)]),
		output, true)
	if exit == -1 or exit == 127:
		return null
	return [exit, "".join(output)]


func test_a_style_block_that_names_concrete_things_is_warned_about() -> void:
	var styles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(STYLES))
	var real: Variant = _config_warnings(JSON.stringify(styles))
	if real == null:
		pending("python3 is not available")
		return
	assert_eq(real[0], 0, real[1])
	assert_eq(String(real[1]).strip_edges(), "", "no shipped style block names a concrete thing")
	# The two mistakes the 2026-12-14 tests made (#90).
	styles["style_blocks"]["v2_like"] = {"text": "Hand-painted crafted details in wrought iron and brass."}
	styles["style_blocks"]["v4_like"] = {"text": "Natural things such as trees, plants and rocks stay natural."}
	var result: Variant = _config_warnings(JSON.stringify(styles))
	assert_eq(result[0], 0, "a concrete term is a warning, not an error: %s" % result[1])
	var text: String = result[1]
	for term in ["iron", "brass"]:
		assert_string_contains(text, "style block \"v2_like\" names \"%s\"" % term)
	for term in ["trees", "plants", "rocks"]:
		assert_string_contains(text, "style block \"v4_like\" names \"%s\"" % term)


## asset_runs/ (the default RPG_ASSET_DATA) carries a committed .gdignore, so
## Godot never imports it, even when its files arrive by hand (#91).
func test_asset_runs_gdignore_is_committed_and_the_rest_stays_ignored() -> void:
	var root := ProjectSettings.globalize_path("res://")
	assert_true(FileAccess.file_exists("res://asset_runs/.gdignore"), "asset_runs/.gdignore exists")
	var tracked := OS.execute("git", ["-C", root, "check-ignore", "-q", "asset_runs/.gdignore"])
	assert_ne(tracked, 0, "asset_runs/.gdignore is not gitignored")
	var other := OS.execute("git", ["-C", root, "check-ignore", "-q", "asset_runs/x/model.glb"])
	assert_eq(other, 0, "the rest of asset_runs/ stays gitignored")

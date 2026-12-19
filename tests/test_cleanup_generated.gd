extends GutTest
## tools/blender/cleanup_generated.py (docs/ASSET_PIPELINE.md, "The
## cleanup"), which turns the AI asset pipeline's raw models into game
## assets, one Blender worker per model.
##
## - Without Blender (so in CI): a fake worker stands in for Blender, to
##   check what the run does around the workers: each asset's manifest
##   entries (its .glb and its three PNG textures beside it, #147) carry its
##   provenance, a worker that crashes or uses too much
##   memory is stopped and reported while the run goes on, and a model that
##   needs a foliage approach is reported and skipped. And the committed
##   mannequin bust that busts are turned by (#96) is symmetric, faces the
##   front and says where it came from.
## - With Blender (locally; skipped when there is none): the real cleanup of
##   tools/blender/sample_dense_glb.py's messy, non-manifold, many-piece
##   chest, and of its shrub, which needs a foliage approach; and of its
##   slatted crate, whose tiny tunnels stop the collapse of LOD0 short of
##   its LODs' ratios, so they come from a coarser shell, on LOD0's
##   texture (#93); and of its bust, turned the other way than its framing
##   asks, whose front the mannequin bust it is registered to finds (#94,
##   #96); and of its leaning box, squared up as a container but left
##   leaning as a prop (#102), and never left further off than it was
##   (#129); and of its bin, whose floor, thinner than a
##   voxel, its shell keeps whole (#111); and of its oval barrel, rounded up
##   as a vessel but left oval as a prop (#126); and of its vase, whose cast
##   shadow became flat plates at its base, which are dropped, and its pair
##   of boots, one on a doormat as flat as a shadow, which keep every piece
##   (#143); and of its vest, a hollow garment whose cloth is thinner than a
##   voxel, which breaks up when remeshed as it is but is not foliage, so it
##   is cleaned up whole, while the shrub's leaves still are (#141), and
##   whose LODs show no dark slit where their faces span the gaps between
##   LOD0's UV islands (#146); and of
##   its vase on a dark grey plinth, whose cast shadow is fused to the
##   plinth's foot as a thin sheet of the same grey: the shadow is dropped
##   and the plinth stays (#144); and of its waistcoat, a ghost garment
##   whose hem hangs to two points in front, which stands upright, not on
##   its hem, and faces the front (#145); and of its hair bust, cut off on a
##   slant across its chest, which stands upright, not on that cut (#163);
##   and of its bust with a braid behind one shoulder, turned the other way,
##   which has no clear mirror plane, so the view's turn left it 70 degrees
##   off the front, but the mannequin bust finds its front (#96), by a
##   mirror plane that leaves the braid out, clear by a margin (#171); and
##   make_mannequin_bust.py makes a mannequin bust from the sample bust, and
##   none from a model without a clear mirror plane (#96).
##   And Godot imports a cleaned model,
##   in a project of its own, with its textures as they are: it extracts
##   nothing, so the cleanup's manifest entries are all its files (#147).

const CLEANUP := "res://tools/blender/cleanup_generated.py"
const SAMPLE := "res://tools/blender/sample_dense_glb.py"
const RUN_SH := "res://tools/blender/run.sh"
## The mannequin bust the cleanup turns hair and beards by (#96), and the tool that makes it.
const MANNEQUIN := "res://tools/blender/mannequin_bust.json"
const MAKE_MANNEQUIN := "res://tools/blender/make_mannequin_bust.py"
const BATCH := "res://tests/fixtures/asset_batches/cleanup_sample.json"
const SCRATCH := "user://test_cleanup_generated/"
const STEMS: Array[String] = ["sample_chest_1", "sample_shrub_1"]
## The files of a cleaned model, beside one another: <id>_<n> and these.
const SUFFIXES: Array[String] = [".glb", "_albedo.png", "_normal.png", "_condition.png"]
## How far LOD0's tolerance (0.5% of its size) lets a wall of the leaning
## box tilt from the squared shape's, in degrees (see its test).
const LOD0_TILT_DEG := 0.9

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

## Run in the test's own project: prints each mesh of the imported model
## with the paths of its material's albedo and normal map.
const PROBE := """extends SceneTree
func _init() -> void:
	var scene: Node = load("res://assets/generated/cleanup_sample/sample_box_1.glb").instantiate()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var material := (node as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
		print("%s albedo %s normal %s" % [node.name, material.albedo_texture.resource_path,
			material.normal_texture.resource_path])
	scene.free()
	quit()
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


## The URI of the image of the texture [param slot] (a material's
## textureInfo) of [param gltf]; "" when there is none.
func _texture_uri(gltf: Dictionary, slot: Variant) -> String:
	if not slot is Dictionary:
		return ""
	var texture: Dictionary = gltf.get("textures", [])[int(slot.get("index", 0))]
	return gltf.get("images", [])[int(texture.get("source", 0))].get("uri", "")


## The vertices of the mesh named [param name] in the .glb at [param path],
## loaded as the game would (Y up, the front +Z).
func _glb_vertices(path: String, name: String) -> PackedVector3Array:
	var arrays := _glb_arrays(path, name)
	return arrays[Mesh.ARRAY_VERTEX] if not arrays.is_empty() else PackedVector3Array()


## The surface arrays of the mesh named [param name] in the .glb at [param
## path], and its albedo image as [code]"albedo"[/code]; empty when there is
## no such mesh.
func _glb_arrays(path: String, name: String) -> Dictionary:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		return {}
	var scene: Node = document.generate_scene(state)
	var found := {}
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		if node.name == name:
			var mesh := (node as MeshInstance3D).mesh
			var arrays := mesh.surface_get_arrays(0)
			for i in arrays.size():
				found[i] = arrays[i]
			var material := mesh.surface_get_material(0) as StandardMaterial3D
			if material != null and material.albedo_texture != null:
				found["albedo"] = material.albedo_texture.get_image()
	scene.free()
	return found


## The colour of [param image] at [param uv] (wrapped), nearest texel.
func _texel(image: Image, uv: Vector2) -> Color:
	var x := posmod(int(uv.x * image.get_width()), image.get_width())
	var y := posmod(int(uv.y * image.get_height()), image.get_height())
	return image.get_pixel(x, y)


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
	assert_gt(chest.get("fragments", {}).get("dropped", 0.0), 0.0, "the report counts them")
	assert_eq(chest.get("pieces"), 1.0, "and the chest is left in one piece")

	# Its .glb's material has an albedo and a normal map, each a PNG beside
	# it, referenced, not embedded (#147); the mask is beside it too.
	var glb := out.path_join("sample_chest_1.glb")
	var gltf := _glb_json(glb)
	var material: Dictionary = gltf.get("materials", [{}])[0]
	assert_eq(_texture_uri(gltf, material.get("pbrMetallicRoughness", {}).get("baseColorTexture")),
		"sample_chest_1_albedo.png", "the albedo is the PNG beside it")
	assert_eq(_texture_uri(gltf, material.get("normalTexture")), "sample_chest_1_normal.png",
		"the normal map is the PNG beside it")
	assert_eq(gltf.get("images", []).size(), 2, "no other image")
	for image: Dictionary in gltf.get("images", []):
		assert_false(image.has("bufferView"), "%s is not embedded in the .glb" % image.get("name"))
	for suffix in ["_albedo.png", "_normal.png"]:
		var texture := Image.load_from_file(out.path_join("sample_chest_1" + suffix))
		assert_true(texture != null and texture.get_width() == 1024, "sample_chest_1%s is a 1024 px PNG" % suffix)
	assert_false(_glb_arrays(glb, "sample_chest_1_LOD0").get("albedo") == null,
		"the .glb loads with its albedo, from beside it")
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


func test_godot_imports_a_cleaned_model_as_it_is_and_extracts_nothing() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# The cleanup writes into a project of its own, which Godot then imports
	# as gate 1 does (#147).
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_box_1.glb"), "--shape", "box"])
	assert_eq(made[0], 0, made[1])
	var project := _scratch("project")
	_write(project.path_join("project.godot"), "config_version=5\n\n[application]\n\nconfig/name=\"cleanup import\"\n")
	var out := project.path_join("assets/generated/cleanup_sample")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw, "--out", out])
	assert_eq(result[0], 0, result[1])
	var output := []
	var code := OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", project, "--import"]),
		output, true)
	assert_eq(code, 0, "".join(output))

	# Only Godot's .import files are added: every texture is one of the
	# cleanup's files, which the cleanup lists in the manifest.
	var expected: Array[String] = ["cleanup_report.json"]
	for suffix in SUFFIXES:
		expected.append("sample_box_1" + suffix)
		expected.append("sample_box_1" + suffix + ".import")
	expected.sort()
	var found := Array(DirAccess.get_files_at(out))
	found.sort()
	assert_eq(found, expected, "the cleanup's four files and their .import files, and nothing extracted")
	# Godot's import of it uses those textures.
	_write(project.path_join("probe.gd"), PROBE)
	output = []
	code = OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", project, "-s", "probe.gd"]),
		output, true)
	assert_eq(code, 0, "".join(output))
	var lines := "".join(output).split("\n")
	var used := Array(lines).filter(func(line: String) -> bool: return line.begins_with("sample_box_1_LOD"))
	assert_eq(used.size(), 3, "LOD0 to LOD2: %s" % "".join(output))
	for line: String in used:
		assert_string_contains(line, " albedo res://assets/generated/cleanup_sample/sample_box_1_albedo.png "
			+ "normal res://assets/generated/cleanup_sample/sample_box_1_normal.png", "its imported textures")


func test_lods_of_a_model_with_many_tiny_tunnels_reach_their_ratios_on_lod0s_texture() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_crate_1.glb"), "--shape", "crate"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var crate: Dictionary = _report().get("sample_crate_1", {})
	assert_eq(crate.get("status"), "ok", result[1])
	if crate.get("status") != "ok":
		return

	# The collapse of LOD0 stops short; a coarser shell reaches the ratios.
	var lods: Array = crate["lods"]
	assert_eq(lods.size(), 3, "LOD0, LOD1 and LOD2")
	assert_lte(lods[0], crate["ceiling"])
	assert_lte(lods[1], lods[0] * 0.5 * 1.1, "LOD1 is about half of LOD0: %s" % [lods])
	assert_lte(lods[2], lods[0] * 0.25 * 1.1, "LOD2 is about a quarter of LOD0: %s" % [lods])
	assert_string_contains(result[1], "-voxel shell) triangles", "the report says LOD2 came from a coarser shell")
	assert_false(result[1].contains("stops it short"), "no LOD stays short of its ratio")

	# LOD2 shares LOD0's texture and condition mask, and shows on each part
	# what LOD0 does: the mask's metal (B) on the brass posts at the
	# corners, none on the wooden walls and lid. LOD0 is held to the same.
	var glb := out.path_join("sample_crate_1.glb")
	var gltf := _glb_json(glb)
	assert_eq(gltf.get("images", []).size(), 2, "one albedo and one normal map, for every LOD")
	assert_eq(gltf.get("materials", []).size(), 1, "one material, for every LOD")
	var mask := Image.load_from_file(out.path_join("sample_crate_1_condition.png"))
	assert_not_null(mask, "the condition mask is beside the .glb")
	if mask == null:
		return
	for lod in ["LOD0", "LOD2"]:
		var arrays := _glb_arrays(glb, "sample_crate_1_" + lod)
		assert_false(arrays.is_empty(), "%s loads" % lod)
		if not arrays.is_empty():
			var parts := _metal_on_parts(arrays, mask)
			assert_gt(parts.x, 0.8, "%s: %d%% of the posts' points are metal" % [lod, parts.x * 100])
			assert_lt(parts.y, 0.1, "%s: %d%% of the wood's points are metal" % [lod, parts.y * 100])


## The share of points on the crate's posts (x) and on its wood (y) that
## [param mask] marks as metal, at the UVs of the mesh [param arrays]:
## points on its triangles, at its corners (both |x| and |z| past the
## slats' ends, which are 0.37 of the 0.426 m from the centre to the
## battens' faces) or well away from them.
func _metal_on_parts(arrays: Dictionary, mask: Image) -> Vector2:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	var half := minf(box.size.x, box.size.z) / 2.0
	var weights: Array[Vector3] = [Vector3(1, 1, 1) / 3.0, Vector3(4, 1, 1) / 6.0, Vector3(1, 4, 1) / 6.0,
		Vector3(1, 1, 4) / 6.0]
	var counts := [Vector2i.ZERO, Vector2i.ZERO]  # [metal, all] on the posts, on the wood
	for t in range(0, indices.size(), 3):
		for w in weights:
			var a := indices[t]
			var b := indices[t + 1]
			var c := indices[t + 2]
			var point := vertices[a] * w.x + vertices[b] * w.y + vertices[c] * w.z
			var near := absf(point.x - box.get_center().x) / half
			var far := absf(point.z - box.get_center().z) / half
			var part := -1
			if minf(near, far) > 0.88:
				part = 0
			elif minf(near, far) < 0.7:
				part = 1
			if part < 0:
				continue
			var metal := _texel(mask, uvs[a] * w.x + uvs[b] * w.y + uvs[c] * w.z).b > 0.5
			counts[part] += Vector2i(1 if metal else 0, 1)
	return Vector2(float(counts[0].x) / maxi(counts[0].y, 1), float(counts[1].x) / maxi(counts[1].y, 1))


func test_a_bust_turned_the_other_way_than_its_framing_asks_faces_the_front_by_the_mannequin() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# The hair framing asks for the bust turned 35 degrees to the viewer's
	# left (sample_dense_glb.py's default --yaw -215); the image model turned
	# it 35 degrees to the right instead, as it did the test set's beard. The
	# view's turn would leave it 70 degrees off the front.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_bust_1.glb"), "--shape", "bust",
		"--yaw", "-145", "--levels", "4"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	assert_eq(_report().get("sample_bust_1", {}).get("status"), "ok", result[1])
	assert_string_contains(result[1], "a mannequin bust: its mirror plane nearest 145 deg",
		"the turn the other way fits the mannequin bust best, and its mirror plane there turns it")
	_assert_faces_the_front(out, "sample_bust_1")


## Asserts that LOD0 of [param stem], in [param out], faces the front (+Z
## in Godot): its shoulders span x, and its nose, in the middle of its face,
## is its foremost point (turned 70 degrees off, a shoulder would be).
func _assert_faces_the_front(out: String, stem: String) -> void:
	var vertices := _glb_vertices(out.path_join(stem + ".glb"), stem + "_LOD0")
	assert_gt(vertices.size(), 0, "LOD0 loads")
	if vertices.is_empty():
		return
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	assert_gt(box.size.x, box.size.z * 1.5, "its shoulders span x, across the front: %s" % box)
	for v in vertices:
		if v.z > box.end.z - 0.005:
			assert_lt(absf(v.x - box.get_center().x), 0.02, "only the nose is foremost: %s" % v)


func test_a_bust_with_a_braid_behind_one_shoulder_turned_the_other_way_faces_the_front() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape braid_bust: the bust with a braid that
	# falls from behind its left ear down behind its left shoulder, clear of
	# its back, turned 35 degrees to the viewer's right where the framing
	# asks for the left. The braid spoils its symmetry: its best mirror
	# plane is 2.0-2.1% of its size off, over MIRROR_FIT (1.5%), so before
	# #96 it got the view's turn, 70 degrees off the front. The braid's
	# mirror image, which falls in the air, is left out of the mirror plane
	# near the turn the other way, which is then 0.9-1.0% off, and the
	# mannequin bust fits it best there. Both were on MIRROR_FIT (1.5%)
	# before #171, when the braid was thicker and lay on the front of the
	# shoulder, and pulled the centroid, which the plane goes through,
	# aside: the plane was clear in one run and not in the next, as the
	# sample's triangles come out in a different order each time, so the
	# cleanup samples other points of its surface.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_braid_bust_1.glb"), "--shape", "braid_bust",
		"--yaw", "-145", "--levels", "4"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	assert_eq(_report().get("sample_braid_bust_1", {}).get("status"), "ok", result[1])
	var line: String = result[1].get_slice("sample_braid_bust_1: raw", 1)
	var plane := RegEx.create_from_string("turned ([0-9.]+) deg \\(a mannequin bust: its mirror plane nearest 145 deg, "
		+ "([0-9.]+)% of its size off").search(line)
	assert_not_null(plane, "the mannequin bust finds the side it faces, and its mirror plane there turns it: %s" % line)
	if plane != null:
		assert_lte(float(plane.get_string(2)), 1.2,
			"its mirror plane is clear by a margin, not on MIRROR_FIT (1.5%%): %s" % line)
		assert_almost_eq(float(plane.get_string(1)), 145.0, 1.5, "turned by that plane: %s" % line)
	_assert_faces_the_front(out, "sample_braid_bust_1")


func test_the_mannequin_bust_is_made_from_a_symmetric_bust_and_never_from_an_asymmetric_model() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	var raw := _scratch("raw")
	for shape in ["bust", "shrub"]:
		var made := _blender(SAMPLE, ["--out", raw.path_join(shape + ".glb"), "--shape", shape, "--yaw", "-145",
			"--levels", "4"])
		assert_eq(made[0], 0, made[1])
	var out := _scratch("mannequin.json")
	var result := _blender(MAKE_MANNEQUIN, ["--raw", raw.path_join("bust.glb"), "--out", out])
	assert_eq(result[0], 0, result[1])
	var bust: Variant = JSON.parse_string(FileAccess.get_file_as_string(out))
	assert_true(bust is Dictionary, result[1])
	if not bust is Dictionary:
		return
	assert_eq(bust.get("source"), "bust.glb")
	assert_almost_eq(float(bust.get("turned_deg", 0.0)), 145.0, 1.0, "turned to the front by its mirror plane")
	var points: Array = bust.get("points", [])
	assert_eq(points.size(), 2000)
	var low := Vector3.INF
	var high := -Vector3.INF
	var x_sum := 0.0
	for p: Array in points:
		var v := Vector3(p[0], p[1], p[2])
		low = low.min(v)
		high = high.max(v)
		x_sum += v.x
	assert_almost_eq(x_sum / points.size(), 0.0, 1e-6, "symmetric about x = 0")
	assert_almost_eq(low.x, -high.x, 1e-5, "symmetric about x = 0")
	# At the scale where the whole bust (0.9 wide, its shoulders) is 1
	# across: without the bottom 30% of its height, which is its shoulders,
	# it is as wide as its hair cap (0.36, so 0.4).
	assert_almost_eq(high.x - low.x, 0.4, 0.02, "its shoulders dropped, at the bust's scale: %s %s" % [low, high])

	# A model with no clear mirror plane (the shrub's leaves are anywhere)
	# can't be turned to the front by it: no bust is made from it.
	var refused := _blender(MAKE_MANNEQUIN, ["--raw", raw.path_join("shrub.glb"), "--out", _scratch("shrub.json")])
	assert_ne(refused[0], 0, refused[1])
	assert_string_contains(refused[1], "has no clear mirror plane")
	assert_false(FileAccess.file_exists(_scratch("shrub.json")))


func test_a_leaning_box_is_squared_up_as_a_container_and_left_as_it_is_as_a_prop() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# One raw model, a box whose walls lean (sample_dense_glb.py --shape
	# box): sample_box is a container, a boxy kind, sample_block a prop.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_box_1.glb"), "--shape", "box"])
	assert_eq(made[0], 0, made[1])
	DirAccess.copy_absolute(raw.path_join("sample_box_1.glb"), raw.path_join("sample_block_1.glb"))
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var report := _report()
	for stem in ["sample_box_1", "sample_block_1"]:
		assert_eq(report.get(stem, {}).get("status"), "ok", result[1])
	var box_lines: String = result[1].get_slice("sample_box_1: raw", 1)
	assert_string_contains(box_lines.get_slice("\n  size", 0), "squared up: it leaned")
	var lean: Array = report.get("sample_box_1", {}).get("lean", [0, 0])
	assert_gt(lean[0], 2.0, "it leaned before: %s" % [lean])
	assert_lt(lean[1], 0.5, "it no longer does: %s" % [lean])
	# Squaring up keeps the pass nearest square, so it never leaves a model
	# further off than it was (#129).
	assert_true(lean[1] <= lean[0], "squaring up made it no worse: %s" % [lean])
	var block_lines: String = result[1].get_slice("sample_block_1: raw", 1).get_slice("sample_box_1: raw", 0)
	assert_false(block_lines.contains("squared up"), "a prop is not squared up")
	assert_null(report.get("sample_block_1", {}).get("lean"))

	var box := _sides(_glb_arrays(out.path_join("sample_box_1.glb"), "sample_box_1_LOD0"))
	var block := _sides(_glb_arrays(out.path_join("sample_block_1.glb"), "sample_block_1_LOD0"))
	assert_eq(box.size(), 5, "LOD0 of the box has four walls and a top: %s" % box)
	assert_eq(block.size(), 5, "LOD0 of the block has four walls and a top: %s" % block)
	if box.size() < 5 or block.size() < 5:
		return
	# The squared shape is upright to 0.5 deg (its lean, above); LOD0 may be
	# 0.5% of the box's 0.8 m off it, 4 mm at the top of a wall and 4 mm the
	# other way at its foot, which tilts the 0.58 m wall about 0.8 deg, and a
	# pair of walls 1.6 deg from parallel (a different squared shape, a few
	# micrometres off, simplifies to a different LOD0: 52 triangles 0.12%
	# off before #129, 48 triangles 0.46% off after).
	for side: String in ["+x", "-x", "+z", "-z"]:
		assert_lt(_tilt(box[side]), LOD0_TILT_DEG, "the box's %s wall is upright" % side)
	assert_lt(rad_to_deg(box["+x"].angle_to(-box["-x"])), 2 * LOD0_TILT_DEG, "its side walls are parallel")
	assert_lt(rad_to_deg(box["+z"].angle_to(-box["-z"])), 2 * LOD0_TILT_DEG, "its front and back are parallel")
	assert_lt(rad_to_deg(box["top"].angle_to(Vector3.UP)), 0.5, "its top is level")
	# The block leans as the raw model does, 2 degrees to its side and 3 to
	# its front, give or take what its tolerance lets LOD0 change.
	for side: String in ["+x", "-x"]:
		assert_gt(_tilt(block[side]), 1.0, "the block still leans to its side (%s)" % side)
	for side: String in ["+z", "-z"]:
		assert_gt(_tilt(block[side]), 2.0, "the block still leans to its front (%s)" % side)


## The area-weighted mean normal of each side of the mesh [param arrays]
## (Godot's frame: +Y up, the front +Z): its walls, "+x", "-x", "+z" and
## "-z", and its "top"; of the triangles that face within 30 degrees of
## the side's axis.
func _sides(arrays: Dictionary) -> Dictionary:
	if arrays.is_empty():
		return {}
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var axes := {"+x": Vector3.RIGHT, "-x": Vector3.LEFT, "+z": Vector3.BACK, "-z": Vector3.FORWARD,
		"top": Vector3.UP}
	var sums := {}
	for t in range(0, indices.size(), 3):
		var a := vertices[indices[t]]
		var b := vertices[indices[t + 1]]
		var c := vertices[indices[t + 2]]
		# Godot's front faces wind clockwise: this cross product points out.
		var weighted := (c - a).cross(b - a)
		if weighted.length() == 0.0:
			continue
		for side: String in axes:
			if weighted.normalized().dot(axes[side]) > cos(deg_to_rad(30.0)):
				sums[side] = sums.get(side, Vector3.ZERO) + weighted
	var sides := {}
	for side: String in sums:
		sides[side] = (sums[side] as Vector3).normalized()
	return sides


## How far the wall with the normal [param normal] leans from upright, in
## degrees.
func _tilt(normal: Vector3) -> float:
	return rad_to_deg(asin(absf(normal.y)))


func test_the_thin_floor_of_a_bin_stays_whole_in_its_shell() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape bin: an open bin whose floor is a board
	# 2 mm thick, under a voxel of the 256-voxel shell, tilted a little to
	# the voxels' grid, as Pixal3D models the floor of a crate (#111). A
	# plain remesh keeps it only where the voxels' centres fall inside it:
	# diagonal stripes of holes.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_bin_1.glb"), "--shape", "bin"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	assert_eq(_report().get("sample_bin_1", {}).get("status"), "ok", result[1])
	var glb := out.path_join("sample_bin_1.glb")
	for lod in ["LOD0", "LOD2"]:
		var arrays := _glb_arrays(glb, "sample_bin_1_" + lod)
		assert_false(arrays.is_empty(), "%s loads" % lod)
		if arrays.is_empty():
			continue
		var holes := _floor_holes(arrays)
		assert_gt(holes.y, 0, "%s: its floor was probed" % lod)
		assert_eq(holes.x, 0, "%s: %d of %d points of its floor are holes, not floor" % [lod, holes.x, holes.y])


## How many points of a grid over the bin's inside (x) are under no
## upward-facing triangle of the mesh [param arrays] low enough to be its
## floor, out of how many (y). The bin is 0.8 x 0.6 x 0.4 m with walls
## 0.03 m thick, its floor 0.05 m up (Godot's frame: +Y up).
func _floor_holes(arrays: Dictionary) -> Vector2i:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	var floor_triangles: Array[PackedVector2Array] = []
	for t in range(0, indices.size(), 3):
		var a := vertices[indices[t]]
		var b := vertices[indices[t + 1]]
		var c := vertices[indices[t + 2]]
		# Godot's front faces wind clockwise: this cross product points out.
		var normal := (c - a).cross(b - a)
		if normal.length() > 0.0 and normal.normalized().y > 0.7 and maxf(a.y, maxf(b.y, c.y)) < 0.2:
			floor_triangles.append(PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)]))
	var inside := Vector2(box.size.x, box.size.z) / 2.0 - Vector2(0.07, 0.07)
	var centre := Vector2(box.get_center().x, box.get_center().z)
	var holes := Vector2i.ZERO
	for i in 17:
		for j in 13:
			var point := centre + inside * Vector2(i / 8.0 - 1.0, j / 6.0 - 1.0)
			var covered := false
			for triangle in floor_triangles:
				if Geometry2D.point_is_inside_triangle(point, triangle[0], triangle[1], triangle[2]):
					covered = true
					break
			holes += Vector2i(0 if covered else 1, 1)
	return holes


func test_an_oval_barrel_is_rounded_up_as_a_vessel_and_left_oval_as_a_prop() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# One raw model, a barrel squashed along its depth as Pixal3D squashed
	# the test set's (sample_dense_glb.py --shape barrel: its staves 1.2 : 1,
	# its rim 1.07 : 1): sample_barrel is a vessel, a round kind, sample_tub
	# a prop (an oval washtub, oval on purpose).
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_barrel_1.glb"), "--shape", "barrel"])
	assert_eq(made[0], 0, made[1])
	DirAccess.copy_absolute(raw.path_join("sample_barrel_1.glb"), raw.path_join("sample_tub_1.glb"))
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var report := _report()
	for stem in ["sample_barrel_1", "sample_tub_1"]:
		assert_eq(report.get(stem, {}).get("status"), "ok", result[1])
	var barrel_lines: String = result[1].get_slice("sample_barrel_1: raw", 1).get_slice("sample_tub_1: raw", 0)
	assert_string_contains(barrel_lines.get_slice("\n  size", 0), "rounded up: its round slices")
	var oval: Array = report.get("sample_barrel_1", {}).get("oval", [0, 0])
	assert_gt(oval[0], 1.15, "its slices were oval: %s" % [oval])
	assert_lt(oval[1], 1.02, "they are round within 2%%: %s" % [oval])
	var tub_lines: String = result[1].get_slice("sample_tub_1: raw", 1).get_slice("sample_barrel_1: raw", 0)
	assert_false(tub_lines.contains("rounded up"), "a prop is not rounded up")
	assert_null(report.get("sample_tub_1", {}).get("oval"))

	# Cut across, LOD0 of the barrel is round at every height, its staves
	# and its rim (whose oval the stretch follows: one factor would leave it
	# 11% long the other way); the tub's is as oval as the raw model's.
	var barrel := _glb_arrays(out.path_join("sample_barrel_1.glb"), "sample_barrel_1_LOD0")
	var tub := _glb_arrays(out.path_join("sample_tub_1.glb"), "sample_tub_1_LOD0")
	assert_false(barrel.is_empty() or tub.is_empty(), "both LOD0s load")
	if barrel.is_empty() or tub.is_empty():
		return
	for share in [0.1, 0.25, 0.4, 0.55, 0.7, 0.8, 0.975]:
		var round_ratio := _section_ratio(barrel, share)
		var oval_ratio := _section_ratio(tub, share)
		assert_lt(round_ratio, 1.02, "the barrel at %d%% of its height is round: %.3f : 1" % [share * 100, round_ratio])
		if share < 0.9:
			assert_gt(oval_ratio, 1.15, "the tub's staves at %d%% stay oval: %.3f : 1" % [share * 100, oval_ratio])
		else:
			assert_between(oval_ratio, 1.04, 1.1, "the tub's rim stays a little oval: %.3f : 1" % oval_ratio)


## How oval the cross-section of the mesh [param arrays] is at [param share]
## of its height (Godot's frame: +Y up): long : short, of the ellipse with
## the section's area moments. Each triangle the plane cuts adds its piece
## of the outline, turned so the outside is on its right (Green's theorem:
## the pieces need no order, and an inner wall counts as a hole).
func _section_ratio(arrays: Dictionary, share: float) -> float:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	var y := box.position.y + share * box.size.y
	var area := 0.0
	var sx := 0.0
	var sy := 0.0
	var ixx := 0.0
	var iyy := 0.0
	var ixy := 0.0
	for t in range(0, indices.size(), 3):
		var corners: Array[Vector3] = [vertices[indices[t]], vertices[indices[t + 1]], vertices[indices[t + 2]]]
		var cut: Array[Vector2] = []
		for i in 3:
			var a := corners[i]
			var b := corners[(i + 1) % 3]
			if (a.y - y) * (b.y - y) < 0.0:
				var p := a.lerp(b, (y - a.y) / (b.y - a.y))
				cut.append(Vector2(p.x, p.z))
		if cut.size() != 2:
			continue
		# Godot's front faces wind clockwise: this cross product points out.
		var normal := (corners[2] - corners[0]).cross(corners[1] - corners[0])
		var p := cut[0]
		var q := cut[1]
		if normal.x * (q - p).y - normal.z * (q - p).x < 0.0:
			p = cut[1]
			q = cut[0]
		var c := p.x * q.y - q.x * p.y
		area += c / 2.0
		sx += (p.x + q.x) * c / 6.0
		sy += (p.y + q.y) * c / 6.0
		ixx += (p.x * p.x + p.x * q.x + q.x * q.x) * c / 12.0
		iyy += (p.y * p.y + p.y * q.y + q.y * q.y) * c / 12.0
		ixy += (p.x * q.y + 2.0 * p.x * p.y + 2.0 * q.x * q.y + q.x * p.y) * c / 24.0
	if area <= 0.0:
		return INF
	var cx := sx / area
	var cy := sy / area
	var mxx := ixx / area - cx * cx
	var myy := iyy / area - cy * cy
	var mxy := ixy / area - cx * cy
	var spread := sqrt((mxx - myy) * (mxx - myy) / 4.0 + mxy * mxy)
	return sqrt(((mxx + myy) / 2.0 + spread) / ((mxx + myy) / 2.0 - spread))


func test_cast_shadow_plates_at_the_base_are_dropped_and_a_pair_keeps_both_pieces() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape vase: a round vase 0.3 m across and 0.5 m
	# high whose cast shadow is two flat plates on the ground beside it, as
	# Pixal3D built the test set's potion bottle's (#143); they reach
	# further than the vase, so they make its longest side. --shape boots:
	# a pair of boots, each a separate piece, the left one on a doormat as
	# flat as a shadow plate, with a gap under the boot.
	var raw := _scratch("raw")
	for shape in ["vase", "boots"]:
		var made := _blender(SAMPLE, ["--out", raw.path_join("sample_%s_1.glb" % shape), "--shape", shape])
		assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var report := _report()
	var vase: Dictionary = report.get("sample_vase_1", {})
	var pair: Dictionary = report.get("sample_boots_1", {})
	assert_eq(vase.get("status"), "ok", result[1])
	assert_eq(pair.get("status"), "ok", result[1])
	assert_eq(vase.get("pieces"), 1.0, "the vase's shell is the vase alone")
	assert_eq(vase.get("shadows", {}).get("dropped"), 2.0, "the report lists both plates, for the triage app")
	assert_gt(vase.get("shadows", {}).get("dropped_area", 0.0), 0.1, "with their share of the area")
	assert_string_contains(result[1].get_slice("sample_vase_1: raw", 1), "dropped 2 cast shadows at its base")
	assert_eq(pair.get("pieces"), 3.0, "both boots and the doormat the left one stands on stay")
	assert_eq(pair.get("shadows", {}).get("dropped"), 0.0, "nothing of the pair is a shadow")

	# LOD0 of the vase is the vase: as wide as it is deep (no plate beside
	# it), 0.5 m high (its size, now that no plate makes its longest side)
	# and centred on its origin. The pair's is as wide as both boots and
	# the doormat.
	var lod0 := _glb_vertices(out.path_join("sample_vase_1.glb"), "sample_vase_1_LOD0")
	assert_false(lod0.is_empty(), "the vase's LOD0 loads")
	if lod0.is_empty():
		return
	var box := AABB(lod0[0], Vector3.ZERO)
	for v in lod0:
		box = box.expand(v)
	assert_almost_eq(box.size.y, 0.5, 0.005, "the vase is its size high: %s" % box)
	assert_almost_eq(box.size.x, 0.3, 0.01, "and 0.3 m across: %s" % box)
	assert_almost_eq(box.size.z, 0.3, 0.01, "both ways: %s" % box)
	assert_lt(Vector2(box.get_center().x, box.get_center().z).length(), 0.005, "centred: %s" % box)
	var boots := _glb_vertices(out.path_join("sample_boots_1.glb"), "sample_boots_1_LOD0")
	assert_false(boots.is_empty(), "the pair's LOD0 loads")
	var low := INF
	var high := -INF
	for v in boots:
		low = minf(low, v.x)
		high = maxf(high, v.x)
	assert_almost_eq(high - low, 0.375, 0.01, "the pair keeps the doormat beside the right boot")


func test_a_hollow_garment_of_thin_cloth_is_cleaned_up_without_slits_and_leaves_are_still_foliage() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape vest: a vest as the gear framing's invisible
	# man wears it, a hollow tube of cloth 0.56 voxels of the 256-voxel shell
	# thick (two faces, closed round its edges), as Pixal3D builds every thin
	# part. Remeshed as it is, it breaks up into lace, as the test set's ghost
	# coat, vest and breastplate and its goggles did, which the foliage test
	# took for leaves (#141); twice as fine, it holds. --shape shrub: 600
	# separate leaves, which break off at any resolution.
	var raw := _scratch("raw")
	for shape in ["vest", "shrub"]:
		var made := _blender(SAMPLE, ["--out", raw.path_join("sample_%s_1.glb" % shape), "--shape", shape])
		assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var report := _report()

	# The vest's cloth broke up as it is (as much as a tree's leaves: 4% of
	# the area or more), and held twice as fine, so it is not foliage.
	var vest: Dictionary = report.get("sample_vest_1", {})
	assert_eq(vest.get("status"), "ok", result[1])
	var vest_lines: String = result[1].get_slice("sample_vest_1: raw", 1).get_slice("sample_shrub_1: raw", 0)
	var thin := RegEx.create_from_string("thin sheets, not foliage: ([0-9.]+)% .* but ([0-9.]+)% at 512 voxels")
	var found := thin.search(vest_lines)
	assert_not_null(found, "the report says its cloth is thin sheets, not foliage: %s" % vest_lines)
	if found == null:
		return
	assert_gte(found.get_string(1).to_float(), 4.0, "it breaks up as it is, as the ghost garments did")
	assert_lt(found.get_string(2).to_float(), 1.0, "but holds at 512 voxels")
	# Its shell, grown before the remesh, keeps the cloth whole: one piece,
	# with nothing dropped that matters.
	assert_eq(vest.get("pieces"), 1.0, "its shell is one piece")
	assert_lt(vest.get("fragments", {}).get("dropped_area", 1.0), 0.01, "and loses no cloth")

	# LOD0 is the whole vest, 0.6 m high (gear's size): every ray from its
	# middle out through its cloth, below the armholes, meets it.
	var arrays := _glb_arrays(out.path_join("sample_vest_1.glb"), "sample_vest_1_LOD0")
	assert_false(arrays.is_empty(), "LOD0 loads")
	if arrays.is_empty():
		return
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		box = box.expand(v)
	assert_almost_eq(box.size.y, 0.6, 0.006, "it is its size high: %s" % box)
	var misses := 0
	var rays := 0
	for height in [0.05, 0.12, 0.19, 0.26]:
		for k in 24:
			var from := Vector3(box.get_center().x, height, box.get_center().z)
			var direction := Vector3(cos(TAU * k / 24.0), 0.0, sin(TAU * k / 24.0))
			var hit := false
			for t in range(0, indices.size(), 3):
				if Geometry3D.ray_intersects_triangle(from, direction, vertices[indices[t]], vertices[indices[t + 1]],
						vertices[indices[t + 2]]) != null:
					hit = true
					break
			misses += 0 if hit else 1
			rays += 1
	assert_eq(misses, 0, "%d of %d rays out through its cloth meet no LOD0 triangle" % [misses, rays])

	# No LOD shows a dark slit: every point of every LOD's triangles is on
	# a texel the bake filled, not on the black between LOD0's UV islands,
	# which some of LOD2's faces span (#146).
	for lod in ["LOD0", "LOD1", "LOD2"]:
		var lod_arrays := _glb_arrays(out.path_join("sample_vest_1.glb"), "sample_vest_1_" + lod)
		assert_true(lod_arrays.has("albedo"), "%s loads with its albedo" % lod)
		if lod_arrays.has("albedo"):
			var unbaked := _unbaked_points(lod_arrays)
			assert_eq(unbaked.x, 0, "%s: %d of %d points are on unbaked texels" % [lod, unbaked.x, unbaked.y])

	# The shrub's leaves still break off twice as fine: it needs a foliage
	# approach.
	var shrub: Dictionary = report.get("sample_shrub_1", {})
	assert_eq(shrub.get("status"), "foliage", result[1])
	assert_string_contains(str(shrub.get("reason")), "still does at 512 voxels")
	assert_false(FileAccess.file_exists(out.path_join("sample_shrub_1.glb")), "nothing is written for it")


## How many points of the triangles of the mesh [param arrays] (its
## centre and three points near its corners, each) are on texels of its
## albedo that the bake left black (x), of how many (y). The samples'
## cloth is nowhere darker than about 0.3 in any channel.
func _unbaked_points(arrays: Dictionary) -> Vector2i:
	var albedo: Image = arrays["albedo"]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var weights: Array[Vector3] = [Vector3(1, 1, 1) / 3.0, Vector3(4, 1, 1) / 6.0, Vector3(1, 4, 1) / 6.0,
		Vector3(1, 1, 4) / 6.0]
	var counts := Vector2i.ZERO
	for t in range(0, indices.size(), 3):
		for w in weights:
			var uv := uvs[indices[t]] * w.x + uvs[indices[t + 1]] * w.y + uvs[indices[t + 2]] * w.z
			var colour := _texel(albedo, uv)
			counts += Vector2i(1 if maxf(colour.r, maxf(colour.g, colour.b)) < 0.05 else 0, 1)
	return counts


func test_a_cast_shadow_fused_to_the_foot_is_dropped_and_the_plinth_it_runs_into_stays() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape skirt: a light vase 0.5 m high on a dark,
	# cool grey plinth (0.2 m across, 4 cm high, narrower than the vase's
	# belly), with its cast shadow fused to the plinth's foot, as Pixal3D
	# fused part of the test set's potion bottle's (#144): a sheet 1 mm thick
	# on the ground, of the plinth's grey, reaching 12 cm out from the plinth
	# on one side and running into it. The plinth is as dark and as grey as
	# the shadow, so only its shape keeps it.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_skirt_1.glb"), "--shape", "skirt"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	var skirt: Dictionary = _report().get("sample_skirt_1", {})
	assert_eq(skirt.get("status"), "ok", result[1])
	assert_eq(skirt.get("pieces"), 1.0, "its shell is the vase on its plinth, in one piece")
	assert_eq(skirt.get("shadows", {}).get("dropped"), 1.0, "the report lists the shadow, for the triage app")
	assert_eq(skirt.get("shadows", {}).get("fused"), 1.0, "as one fused to the model")
	assert_gt(skirt.get("shadows", {}).get("dropped_area", 0.0), 0.03, "with its share of the area")
	assert_string_contains(result[1].get_slice("sample_skirt_1: raw", 1),
		"dropped 1 cast shadow at its base (1 fused to it)")

	# LOD0 is the vase on its plinth, centred on its origin: as wide and as
	# deep as its belly (the shadow made it over 0.1 m wider on one side), and
	# at the ground as wide as its plinth, all round, and no wider.
	var lod0 := _glb_vertices(out.path_join("sample_skirt_1.glb"), "sample_skirt_1_LOD0")
	assert_false(lod0.is_empty(), "LOD0 loads")
	if lod0.is_empty():
		return
	var box := AABB(lod0[0], Vector3.ZERO)
	for v in lod0:
		box = box.expand(v)
	assert_almost_eq(box.size.y, 0.5, 0.005, "it is its size high: %s" % box)
	assert_almost_eq(box.size.x, 0.26, 0.01, "as wide as its belly: %s" % box)
	assert_almost_eq(box.size.z, 0.26, 0.01, "both ways: %s" % box)
	assert_lt(Vector2(box.get_center().x, box.get_center().z).length(), 0.005, "centred: %s" % box)
	var reach := {}
	for v in lod0:
		if v.y - box.position.y > 0.02:
			continue
		var side := "+x" if v.x > absf(v.z) else "-x" if -v.x > absf(v.z) else "+z" if v.z > 0.0 else "-z"
		reach[side] = maxf(reach.get(side, 0.0), Vector2(v.x, v.z).length())
	assert_eq(reach.size(), 4, "its plinth stands on the ground all round: %s" % reach)
	for side in reach:
		assert_almost_eq(reach[side], 0.1, 0.01, "at the ground it is its plinth, no wider (%s): %s" % [side, reach])


func test_a_ghost_garment_with_a_pointed_hem_stands_upright_and_not_on_its_hem() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape waistcoat: the vest, its hem cut to two
	# points in front that hang 0.12 m lower than its back, with a notch
	# between them, as the test set's vest's V-front did (#145). Its hem
	# (but the notch) lies on one plane, about 20 degrees off level and the
	# largest flat face of its hull (7%), on which the cleanup stood it: it
	# leaned 20.5 degrees and came out 0.39 m deep. Gear is a ghost garment,
	# held upright by its invisible body, so only the view's pitch (0) is
	# undone.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_waistcoat_1.glb"), "--shape", "waistcoat"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	assert_eq(_report().get("sample_waistcoat_1", {}).get("status"), "ok", result[1])
	var lines: String = result[1].get_slice("sample_waistcoat_1: raw", 1)
	assert_string_contains(lines, "a ghost garment, held upright by its invisible body, so not stood on its hem")
	assert_string_contains(lines, "its mirror plane lined up with the front", "its symmetry turns it to the front")

	# LOD0 stands upright, 0.6 m high (gear's size): as deep as the
	# waistcoat (0.4 m of its 1.12 m), not leaning, and wider than deep.
	var lod0 := _glb_vertices(out.path_join("sample_waistcoat_1.glb"), "sample_waistcoat_1_LOD0")
	assert_false(lod0.is_empty(), "LOD0 loads")
	if lod0.is_empty():
		return
	var box := AABB(lod0[0], Vector3.ZERO)
	for v in lod0:
		box = box.expand(v)
	assert_almost_eq(box.size.y, 0.6, 0.006, "it is its size high: %s" % box)
	assert_lt(box.size.z, 0.24, "it doesn't lean (stood on its hem, it was 0.39 m deep): %s" % box)
	assert_gt(box.size.x, box.size.z * 1.5, "it spans x, across the front: %s" % box)
	# Its points, the lowest of it, are at its front (+Z), one either side
	# of the notch: facing sideways, they would be at a side.
	var left := 0
	var right := 0
	for v in lod0:
		if v.y - box.position.y > 0.005:
			continue
		assert_gt(v.z, box.get_center().z, "only its front is lowest: %s" % v)
		left += 1 if v.x < box.get_center().x - 0.01 else 0
		right += 1 if v.x > box.get_center().x + 0.01 else 0
	assert_true(left > 0 and right > 0, "a point either side of the front: %d left, %d right" % [left, right])


func test_a_hair_bust_cut_off_on_a_slant_stands_upright_and_not_on_its_cut() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	# sample_dense_glb.py --shape cut_bust: the bust, cut off across its
	# chest on a plane that slants 25 degrees down towards its back, as the
	# images cut queue_01's busts off (#163). That cut is the largest flat
	# face of its hull (16%), on which the cleanup stood it: it leaned 25
	# degrees and came out 0.27 m deep. Hair is made on a mannequin bust,
	# so only the view's pitch (0) is undone.
	var raw := _scratch("raw")
	var made := _blender(SAMPLE, ["--out", raw.path_join("sample_cut_bust_1.glb"), "--shape", "cut_bust",
		"--levels", "4"])
	assert_eq(made[0], 0, made[1])
	var out := _scratch("out")
	var result := _blender(CLEANUP, ["--batch", ProjectSettings.globalize_path(BATCH), "--in", raw,
		"--out", out, "--report", _scratch("report.json")])
	assert_eq(result[0], 0, result[1])
	assert_eq(_report().get("sample_cut_bust_1", {}).get("status"), "ok", result[1])
	var lines: String = result[1].get_slice("sample_cut_bust_1: raw", 1)
	assert_string_contains(lines, "a mannequin bust, so not stood on the cut across its chest")
	assert_string_contains(lines, "a mannequin bust: its mirror plane nearest 215 deg",
		"the view's turn fits the mannequin bust best, and its mirror plane there turns it to the front")

	# LOD0 stands upright: as deep as the bust (0.23 m), and its cut
	# slanting down to its back, so only its back is lowest (stood on its
	# cut, all of the cut was).
	var lod0 := _glb_vertices(out.path_join("sample_cut_bust_1.glb"), "sample_cut_bust_1_LOD0")
	assert_false(lod0.is_empty(), "LOD0 loads")
	if lod0.is_empty():
		return
	var box := AABB(lod0[0], Vector3.ZERO)
	for v in lod0:
		box = box.expand(v)
	assert_lt(box.size.z, 0.25, "it doesn't lean (stood on its cut, it was 0.27 m deep): %s" % box)
	assert_gt(box.size.x, box.size.z * 1.5, "its shoulders span x, across the front: %s" % box)
	for v in lod0:
		if v.y - box.position.y < 0.005:
			assert_lt(v.z, box.get_center().z, "only its back is lowest: %s" % v)

extends GutTest
## The triage app (#135; docs/ASSET_PIPELINE.md, "Queue and triage"):
## scripts/debug/asset_triage_data.gd and scenes/debug/asset_triage.tscn,
## on a scratch project holding copies of the manifest, the verdicts, the
## vocabulary, the two_images batch and a queue.
##
## - It lists exactly the cleaned models that are draft and have no
##   verdict; the verdicts it writes pass asset_queue.py's validation; a
##   reprompt without a note is refused; its tag buttons follow
##   review_tags.json. Approved models are listed only when asked for, are
##   shown as the others are, and take no verdict (#353).
## - End to end, the scene loads a small cleaned model (made here in
##   Godot's own glTF writer, in the cleanup's layout: its albedo and
##   normal map PNGs beside it, referenced by URI, #147; and, when Blender is
##   installed, tools/blender/sample_dense_glb.py's box cleaned up by
##   tools/blender/cleanup_generated.py), tags it keep, and the verdict is
##   in the file and the model off the list.
## - The estimate panel shows the laptop time from a scratch queue, and the
##   error when the script fails.

const SCENE := preload("res://scenes/debug/asset_triage.tscn")
const QUEUE_PY := "res://tools/asset_pipeline/asset_queue.py"
const TAGS := "res://tools/asset_pipeline/review_tags.json"
const TWO_IMAGES := "res://tests/fixtures/asset_batches/two_images.json"
const CLEANUP := "res://tools/blender/cleanup_generated.py"
const SAMPLE := "res://tools/blender/sample_dense_glb.py"
const RUN_SH := "res://tools/blender/run.sh"
const CLEANUP_SAMPLE := "res://tests/fixtures/asset_batches/cleanup_sample.json"
const DETAILED := "res://tools/blender/build_detailed_props.py"
const DETAILED_SAMPLE := preload("res://tests/assets/detailed_prop_sample.gd")
const SCRATCH := "user://test_asset_triage/"
## The cleaned lanterns of the two_images batch: <n> and the suffix.
const LANTERN := "res://assets/generated/two_images/brass_lantern_%d%s"
## The files of a cleaned model (tools/blender/cleanup_generated.py, #147):
## the .glb, the albedo and normal map it references, the condition mask.
const SUFFIXES: Array[String] = [".glb", "_albedo.png", "_normal.png", "_condition.png"]
## The colour of the albedo _make_glb() gives a model.
const ALBEDO_COLOUR := Color(0.8, 0.4, 0.2)

var _root := ""


func before_each() -> void:
	if OS.get_name() == "Windows":
		pending("the pipeline runs on Linux")
		return
	_root = ProjectSettings.globalize_path(SCRATCH)
	OS.execute("rm", PackedStringArray(["-rf", _root]))
	_write("asset_batches/two_images.json", FileAccess.get_file_as_string(TWO_IMAGES))
	_write("asset_batches/queue.json", "{\"_comment\": \"\", \"requests\": []}\n")
	_write("tools/asset_reviews.json", "{\"_comment\": \"the verdicts\", \"verdicts\": {}}\n")
	_write("review_tags.json", FileAccess.get_file_as_string(TAGS))
	# Lantern 1 and 2 are draft, 3 approved; and an asset of another tool.
	var assets := {"res://assets/gear/cap.glb": {"tool": "res://tools/blender/fit_gear.py", "status": "draft"}}
	for n in [1, 2, 3]:
		for suffix in SUFFIXES:
			assets[LANTERN % [n, suffix]] = {"tool": CLEANUP, "status": "approved" if n == 3 else "draft",
				"batch": "two_images", "id": "brass_lantern", "variant": n, "image_sha256": "ab".repeat(32)}
	_write_json("tools/asset_manifest.json", {"_comment": "", "assets": assets, "hand_made": []})


func after_all() -> void:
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


func _has_python() -> bool:
	return OS.execute("sh", PackedStringArray(["-c", "command -v python3"])) == 0


func _has_blender() -> bool:
	return OS.execute("sh", PackedStringArray(["-c", "command -v \"${BLENDER:-blender}\""])) == 0


## The data of the scratch project, read.
func _data() -> AssetTriageData:
	var data := AssetTriageData.new(_root)
	data.tags_path = _path("review_tags.json")
	data.asset_data = _path("asset_data")
	assert_eq(data.reload(), "")
	return data


## Runs asset_queue.py [param args] on the scratch project; [exit code,
## output].
func _queue(args: Array) -> Array:
	var argv := PackedStringArray(["-I", ProjectSettings.globalize_path(QUEUE_PY)])
	for arg: String in args:
		argv.append(arg)
	argv.append_array(["--root", _root, "--tags", _path("review_tags.json")])
	var output := []
	var code := OS.execute("python3", argv, output, true)
	return [code, "".join(output)]


## Writes a small cleaned model, in the cleanup's layout (meshes
## <stem>_LOD0 and _LOD1, a material), to [param path], in Godot's own
## glTF writer.
func _make_glb(path: String) -> void:
	var stem := path.get_file().get_basename()
	var scene := Node3D.new()
	scene.name = stem
	for i in 2:
		var shape := BoxMesh.new()
		shape.size = Vector3(0.8, 0.6, 0.5) * (1.0 - 0.1 * i)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shape.get_mesh_arrays())
		mesh.surface_set_material(0, StandardMaterial3D.new())
		var instance := MeshInstance3D.new()
		instance.name = "%s_LOD%d" % [stem, i]
		instance.mesh = mesh
		scene.add_child(instance)
		instance.owner = scene
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	assert_eq(document.append_from_scene(scene, state), OK)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	assert_eq(document.write_to_filesystem(state, path), OK)
	scene.free()
	_reference_textures(path)


## Gives the .glb at [param path] the cleanup's textures (#147): an albedo
## of [constant ALBEDO_COLOUR] and a flat normal map, PNGs beside it that
## its material references by URI, and the condition mask.
func _reference_textures(path: String) -> void:
	var stem := path.get_basename()
	for texture: Array in [["_albedo.png", ALBEDO_COLOUR], ["_normal.png", Color(0.5, 0.5, 1.0)],
			["_condition.png", Color(0, 0, 0)]]:
		var image := Image.create(4, 4, false, Image.FORMAT_RGB8)
		image.fill(texture[1])
		assert_eq(image.save_png(stem + texture[0]), OK)
	var bytes := FileAccess.get_file_as_bytes(path)
	var length := bytes.decode_u32(12)
	var gltf: Dictionary = JSON.parse_string(bytes.slice(20, 20 + length).get_string_from_utf8())
	var rest := bytes.slice(20 + length)
	var name := path.get_file().get_basename()
	gltf["images"] = [{uri = name + "_albedo.png", mimeType = "image/png"},
		{uri = name + "_normal.png", mimeType = "image/png"}]
	gltf["textures"] = [{source = 0}, {source = 1}]
	for material: Dictionary in gltf.get("materials", []):
		material["pbrMetallicRoughness"] = {baseColorTexture = {index = 0}}
		material["normalTexture"] = {index = 1}
	var text := JSON.stringify(gltf).to_utf8_buffer()
	while text.size() % 4 != 0:
		text.append(0x20)
	var out := PackedByteArray()
	out.resize(20)
	out.encode_u32(0, 0x46546C67)
	out.encode_u32(4, 2)
	out.encode_u32(8, 20 + text.size() + rest.size())
	out.encode_u32(12, text.size())
	out.encode_u32(16, 0x4E4F534A)
	out.append_array(text)
	out.append_array(rest)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(out)
	file.close()


## The files of brass lantern [param n], as the app lists them: sorted.
func _lantern_files(n: int) -> Array[String]:
	var files: Array[String] = []
	for suffix in SUFFIXES:
		files.append(LANTERN % [n, suffix])
	files.sort()
	return files


## The scene on [param data], in the tree.
func _scene(data: AssetTriageData) -> Control:
	var scene: Control = SCENE.instantiate()
	scene.data = data
	add_child_autofree(scene)
	await wait_process_frames(2)
	return scene


# --- The list -------------------------------------------------------------------


func test_the_list_holds_exactly_the_draft_unreviewed_models() -> void:
	_write_json("tools/asset_reviews.json", {"_comment": "", "verdicts": {"two_images/brass_lantern_2": {
		"tag": "keep", "note": "", "in_source_image": false, "date": "2026-12-15", "files": []}}})
	var data := _data()
	assert_eq(data.models(), ["two_images/brass_lantern_1"] as Array[String],
		"lantern 2 has a verdict, lantern 3 is approved, the cap isn't the cleanup's")
	assert_eq(data.models(true), ["two_images/brass_lantern_1", "two_images/brass_lantern_2"] as Array[String],
		"the filter shows the triaged ones too, never an approved one")
	var model := data.model("two_images/brass_lantern_1")
	assert_eq(model.files, _lantern_files(1), "its files: the .glb and its three textures")
	assert_eq(model.glb, _path("assets/generated/two_images/brass_lantern_1.glb"))
	assert_eq(data.source_image_path("two_images/brass_lantern_1"),
		_path("asset_data/two_images/brass_lantern_1.png"))


func test_approved_models_are_listed_only_when_asked_for() -> void:
	var data := _data()
	data.verdicts["two_images/brass_lantern_2"] = {"tag": "reroll", "date": "2026-12-15"}
	assert_eq(data.models(false, true), ["two_images/brass_lantern_1", "two_images/brass_lantern_3"] as Array[String],
		"the approved one joins the one to triage, the triaged one doesn't")
	assert_eq(data.models(true, true).size(), 3, "both filters together")
	var manifest: Dictionary = _read_json("tools/asset_manifest.json")
	manifest.assets[LANTERN % [3, "_albedo.png"]].status = "draft"
	_write_json("tools/asset_manifest.json", manifest)
	assert_does_not_have(_data().models(true, true), "two_images/brass_lantern_3", "one file of it is not approved")


func test_end_to_end_an_approved_model_is_shown_and_takes_no_verdict() -> void:
	for n in [1, 3]:
		_make_glb(_path("assets/generated/two_images/brass_lantern_%d.glb" % n))
	var reviews := {"_comment": "", "verdicts": {"two_images/brass_lantern_3": {"tag": "keep", "note": "",
		"in_source_image": false, "date": "2026-12-15", "files": [], "applied": "2026-12-15"}}}
	_write_json("tools/asset_reviews.json", reviews)
	var before := FileAccess.get_file_as_string(_path("tools/asset_reviews.json"))
	var scene := await _scene(_data())
	var toggle: CheckButton = scene.find_child("ShowApproved", true, false)
	assert_false(toggle.button_pressed, "off at the start")
	assert_does_not_have(scene.keys, "two_images/brass_lantern_3")
	var waiting: String = scene.get_list_window().get_footer_note().text
	assert_eq(waiting, "2 to triage")

	toggle.button_pressed = true
	var index: int = scene.keys.find("two_images/brass_lantern_3")
	assert_gt(index, -1, "the switch lists it")
	assert_eq(scene.current_key(), "two_images/brass_lantern_1", "the one shown stays shown")
	assert_eq(scene.get_list().get_rows()[index].aside, "approved")
	assert_eq(scene.get_list_window().get_footer_note().text, waiting, "it doesn't wait for a verdict")
	scene.select_model(index)
	assert_not_null(scene.get_model(), "it is shown")
	assert_string_contains(_status(scene), "LOD0 of 2, 12 triangles")
	_press_l(scene)
	assert_string_contains(_status(scene), "LOD1 of 2", "L steps through its LODs")
	assert_string_contains(scene.find_child("Current", true, false).text, "Approved, so it takes no verdict. Verdict: keep")

	for button: Button in scene.tag_buttons.values():
		assert_true(button.disabled, "%s is off" % button.text)
	assert_true(scene.defect_picker.disabled)
	assert_false(scene.note_field.editable)
	assert_false(scene.in_source_toggle.visible)
	scene.defect_picker.select(0)
	scene.defect_picker.item_selected.emit(0)
	assert_true(scene.cleanup_button.disabled, "a defect picked doesn't turn Cleanup on")
	assert_string_contains(scene.give_verdict("drop"), "waiting for a verdict", "and a verdict is refused")
	assert_ne(scene.give_defect(), "")
	assert_eq(FileAccess.get_file_as_string(_path("tools/asset_reviews.json")), before, "nothing is written")

	scene.select_model(0)
	assert_false((scene.tag_buttons["keep"] as Button).disabled, "a draft still takes one")
	assert_false(scene.defect_picker.disabled)
	toggle.button_pressed = false
	assert_does_not_have(scene.keys, "two_images/brass_lantern_3")


# --- The verdicts ---------------------------------------------------------------


func test_verdicts_it_writes_pass_the_queue_tools_validation() -> void:
	if not _has_python():
		pending("python3 is not available")
		return
	var data := _data()
	assert_eq(data.set_verdict("two_images/brass_lantern_1", "reprompt", "  the panes should be green  "), "")
	assert_eq(data.set_verdict("two_images/brass_lantern_2", "cleanup:oval", "", true), "")
	var verdicts: Dictionary = _read_json("tools/asset_reviews.json")["verdicts"]
	assert_eq(verdicts.keys(), ["two_images/brass_lantern_1", "two_images/brass_lantern_2"])
	var reprompt: Dictionary = verdicts["two_images/brass_lantern_1"]
	assert_eq(reprompt.tag, "reprompt")
	assert_eq(reprompt.note, "the panes should be green", "the note, trimmed")
	assert_eq(reprompt.date, Time.get_date_string_from_system())
	assert_eq(reprompt.files, _lantern_files(1))
	assert_eq(verdicts["two_images/brass_lantern_2"].in_source_image, true)
	assert_eq(_read_json("tools/asset_reviews.json")["_comment"], "the verdicts", "the comment is kept")

	var listed := _queue(["list"])
	assert_eq(listed[0], 0, "asset_queue.py accepts the verdicts: " + listed[1])
	var applied := _queue(["apply-reviews", "--dry-run"])
	assert_eq(applied[0], 0, "and could apply them: " + applied[1])
	assert_string_contains(applied[1], "two_images/brass_lantern_1: reprompt: queued")
	assert_string_contains(applied[1], "two_images/brass_lantern_2: cleanup:oval: already queued")


func test_a_reprompt_without_a_note_is_refused() -> void:
	var data := _data()
	var before := FileAccess.get_file_as_string(_path("tools/asset_reviews.json"))
	assert_string_contains(data.set_verdict("two_images/brass_lantern_1", "reprompt", "   "), "needs a note")
	assert_string_contains(data.set_verdict("two_images/brass_lantern_1", "bogus"), "unknown tag")
	assert_string_contains(data.set_verdict("two_images/brass_lantern_3", "keep"), "no cleaned model",
		"an approved model can't be triaged")
	assert_eq(FileAccess.get_file_as_string(_path("tools/asset_reviews.json")), before, "nothing is written")
	assert_eq(data.models(), ["two_images/brass_lantern_1", "two_images/brass_lantern_2"] as Array[String])


func test_a_later_verdict_keeps_the_earlier_one_in_previous() -> void:
	if not _has_python():
		pending("python3 is not available")
		return
	var data := _data()
	assert_eq(data.set_verdict("two_images/brass_lantern_1", "keep"), "")
	assert_eq(data.set_verdict("two_images/brass_lantern_1", "reroll", "a bad draw"), "")
	var verdict: Dictionary = _read_json("tools/asset_reviews.json")["verdicts"]["two_images/brass_lantern_1"]
	assert_eq(verdict.tag, "reroll")
	assert_eq(verdict.previous.size(), 1)
	assert_eq(verdict.previous[0].tag, "keep")
	assert_false(verdict.previous[0].has("previous"))
	assert_eq(_queue(["list"])[0], 0, "still valid")


func test_the_file_reads_as_the_queue_tool_writes_it() -> void:
	if not _has_python():
		pending("python3 is not available")
		return
	var data := _data()
	assert_eq(data.set_verdict("two_images/brass_lantern_2", "reprompt", "glass \"panes\", not / bars é"), "")
	assert_eq(data.set_verdict("two_images/brass_lantern_1", "keep"), "")
	# What asset_queue.py writes, from a script file (OS.execute's arguments
	# can't hold quotes).
	_write("reviews_text.py", "import sys\nsys.path.insert(0, sys.argv[1])\nimport asset_queue\n"
		+ "sys.stdout.write(asset_queue.Project(sys.argv[2], sys.argv[3]).reviews_text())\n")
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-I", _path("reviews_text.py"),
		ProjectSettings.globalize_path("res://tools/asset_pipeline"), _root, _path("review_tags.json")]), output, true)
	assert_eq(code, 0, "".join(output))
	assert_eq(FileAccess.get_file_as_string(_path("tools/asset_reviews.json")), "".join(output),
		"byte for byte what apply-reviews would write, so its diffs stay small")


# --- The detailed props ----------------------------------------------------------


## Adds a chest of build_detailed_props.py (#334) to the scratch project, with
## [param status] in the manifest and the "keep" that approved the cleanup's
## model it replaced.
func _add_chest(status := "draft") -> void:
	DETAILED_SAMPLE.write(_path("assets/generated/two_images/chest_1.glb"))
	var manifest: Dictionary = _read_json("tools/asset_manifest.json")
	for suffix: String in [".glb", "_albedo.webp"]:
		manifest.assets["res://assets/generated/two_images/chest_1" + suffix] = {"tool": DETAILED, "status": status,
			"batch": "two_images", "id": "chest", "variant": 1, "image_sha256": "ab".repeat(32)}
	_write_json("tools/asset_manifest.json", manifest)
	_write_json("tools/asset_reviews.json", {"_comment": "", "verdicts": {"two_images/chest_1": {
		"tag": "keep", "note": "", "in_source_image": false, "date": "2026-12-15", "files": [], "applied": "2026-12-15"}}})
	_write("assets/generated/two_images/cleanup_report.json", JSON.stringify({"chest_1": {"lods": [400, 200]}}))


func test_a_kept_model_that_was_built_again_waits_for_a_new_verdict() -> void:
	_add_chest()
	var data := _data()
	assert_has(data.models(), "two_images/chest_1", "its files are drafts again")
	assert_true(data.was_rebuilt("two_images/chest_1"))
	data.verdicts["two_images/chest_1"].tag = "reroll"
	assert_does_not_have(data.models(), "two_images/chest_1", "an applied reroll waits for the queue, not for the owner")
	_add_chest("approved")
	data = _data()
	assert_false(data.was_rebuilt("two_images/chest_1"))
	assert_does_not_have(data.models(true), "two_images/chest_1", "an approved one is done")


func _status(scene: Control) -> String:
	return (scene.find_child("Status", true, false) as Label).text


func _press_l(scene: Control) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_L
	event.pressed = true
	scene._unhandled_key_input(event)


## The meshes shown now.
func _shown(scene: Control) -> Array[Node]:
	return scene.get_model().find_children("*", "MeshInstance3D", true, false).filter(
		func(node: MeshInstance3D) -> bool: return node.visible)


## What each step must draw, worked out from the renderer's own surfaces: the
## triangles of each surface at each edge length where one of them changes.
func _expected_triangles(mesh: ArrayMesh) -> Array[int]:
	var changes := {0.0: 0}
	for i in mesh.get_surface_count():
		var surface := RenderingServer.mesh_get_surface(mesh.get_rid(), i)
		var before: int = surface.index_count / 3
		changes[0.0] += before
		for level: Dictionary in surface.get("lods", []):
			var now: int = level.index_data.size() / 6
			changes[level.edge_length] = changes.get(level.edge_length, 0) + now - before
			before = now
	var lengths := changes.keys()
	lengths.sort()
	var total := 0
	var out: Array[int] = []
	for length: float in lengths:
		total += changes[length]
		out.append(total)
	return out


func test_l_steps_through_the_levels_the_import_made() -> void:
	_add_chest()
	var packed := DETAILED_SAMPLE.import(_path("assets/generated/two_images/chest_1.glb"))
	var instance := packed.instantiate()
	var expected := _expected_triangles((instance.get_child(0) as MeshInstance3D).mesh)
	instance.free()
	assert_gt(expected.size(), 2, "the sample has levels")
	var scene := await _scene(_data())
	var chest: int = scene.keys.find("two_images/chest_1")
	scene.select_model(chest)
	assert_eq(scene.lod_count, expected.size())
	for step in expected.size():
		var shown := _shown(scene)
		assert_eq(shown.size(), 1, "one level at a time")
		var mesh := (shown[0] as MeshInstance3D).mesh as ArrayMesh
		var drawn := 0
		for surface in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(surface)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var last := 0
			for index in indices:
				last = maxi(last, index)
			assert_lt(last, (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "its indices are read right")
			drawn += indices.size() / 3
			assert_false(RenderingServer.mesh_get_surface(mesh.get_rid(), surface).has("lods"),
				"the renderer can't swap it for a coarser one")
		assert_eq(drawn, expected[step])
		assert_eq(((shown[0] as MeshInstance3D).get_active_material(1) as ShaderMaterial).shader,
			DETAILED_SAMPLE.GLASS_SHADER, "in the prop's own materials")
		var text := "Level %d of %d%s, %d triangles" % [step + 1, expected.size(), " (full mesh)" if step == 0 else "",
			expected[step]]
		assert_string_contains(_status(scene), text)
		scene.set_view(&"side")
		scene.set_view(&"orbit")
		assert_string_contains(_status(scene), text, "it stays while the view turns")
		_press_l(scene)
	assert_eq(scene.lod, 0, "round again")
	assert_string_contains(_status(scene), "Level 1 of %d (full mesh)" % expected.size())
	_press_l(scene)
	scene.select_model(0 if chest > 0 else 1)
	scene.select_model(chest)
	assert_eq(scene.lod, 0, "a prop starts at its full mesh")


func test_a_detailed_prop_without_levels_says_so() -> void:
	_add_chest()
	var packed := DETAILED_SAMPLE.import(_path("assets/generated/two_images/chest_1.glb"), false)
	assert_not_null(packed)
	var scene := await _scene(_data())
	scene.select_model(scene.keys.find("two_images/chest_1"))
	assert_string_contains(_status(scene), "Full mesh (Godot made no levels at import)")
	_press_l(scene)
	assert_eq(_shown(scene).size(), 1, "L has nothing to step to")


func test_end_to_end_a_detailed_prop_is_shown_and_kept() -> void:
	_add_chest()
	var scene := await _scene(_data())
	scene.select_model(scene.keys.find("two_images/chest_1"))
	assert_eq(scene.current_key(), "two_images/chest_1")
	assert_not_null(scene.get_model(), scene.find_child("Status", true, false).text)
	if scene.get_model() == null:
		return
	var mesh: MeshInstance3D = scene.get_model().find_children("*", "MeshInstance3D", true, false)[0]
	assert_true(mesh.visible)
	assert_eq((mesh.get_active_material(1) as ShaderMaterial).shader, DETAILED_SAMPLE.GLASS_SHADER,
		"in its own materials")
	assert_string_contains(_status(scene), "Full mesh (not imported, so its levels are unknown), 24 triangles")
	_press_l(scene)
	assert_true(mesh.visible, "L has no other LOD to step to")
	assert_string_contains(scene.find_child("Current", true, false).text, "Rebuilt since its verdict: keep, 2026-12-15")
	var rows: Array[Dictionary] = scene.get_number_rows()
	assert_eq(rows.size(), 1)
	assert_string_contains(rows[0].text, "more detail", "not the numbers of the model it replaced")

	(scene.tag_buttons["keep"] as Button).pressed.emit()
	await wait_process_frames(1)
	assert_eq(scene.get_problem_label().text, "")
	assert_does_not_have(scene.keys, "two_images/chest_1", "it has left the list")
	var verdict: Dictionary = _read_json("tools/asset_reviews.json")["verdicts"]["two_images/chest_1"]
	assert_eq(verdict.files.size(), 2, "the new files")
	assert_false(verdict.has("applied"), "to be applied")
	assert_eq(verdict.previous.size(), 1, "the earlier keep is kept")
	if not _has_python():
		return
	var applied := _queue(["apply-reviews"])
	assert_eq(applied[0], 0, applied[1])
	assert_eq(_read_json("tools/asset_manifest.json").assets["res://assets/generated/two_images/chest_1.glb"].status,
		"approved", "asset_queue.py approves it")


# --- The report -----------------------------------------------------------------


func test_report_values_past_their_bounds_are_flagged() -> void:
	var bounds := {"lean_deg": 1.0, "oval": 1.02, "pieces": 1.0, "dropped_area": 0.01}
	var good := {"lods": [1200.0, 600.0, 300.0], "ceiling": 4000.0, "error": 0.004, "tolerance": 0.005,
		"lean": [2.5, 0.1], "oval": null, "pieces": 1.0, "fragments": {"dropped": 2.0, "dropped_area": 0.002},
		"shadows": {"dropped": 2.0, "dropped_area": 0.059}, "bounds": bounds}
	var rows := AssetTriageData.report_rows(good)
	var labels := rows.map(func(row: Dictionary) -> String: return row.label)
	assert_eq(labels, ["Triangles", "Error", "Lean", "Oval", "Fragments", "Shadows"])
	for row in rows:
		assert_false(row.flagged, "%s: %s is within its bound" % [row.label, row.text])
	assert_string_contains(rows[0].text, "LOD0 1200, LOD1 600, LOD2 300 (ceiling 4000)")
	assert_string_contains(rows[2].text, "2.5° → 0.1°")
	assert_eq(rows[3].text, "not rounded up")
	assert_string_contains(rows[4].text, "1 piece; 2 dropped (0.20% of the area)")
	assert_eq(rows[5].text, "2 dropped from its base (5.90% of the area)",
		"the cast shadows the cleanup dropped (#143) are shown, and not flagged: dropping them is the fix")

	var bad := good.duplicate(true)
	bad.lods = [4200.0, 2000.0]
	bad.error = 0.007
	bad.lean = [2.5, 1.6]
	bad.oval = [1.19, 1.05]
	bad.pieces = 3.0
	bad.erase("shadows")
	for row in AssetTriageData.report_rows(bad):
		assert_true(row.flagged, "%s: %s is past its bound" % [row.label, row.text])
	bad = good.duplicate(true)
	bad.fragments.dropped_area = 0.03
	assert_true(AssetTriageData.report_rows(bad)[4].flagged, "a big dropped share may be a part that broke off")
	bad = good.duplicate(true)
	bad.shadows.fused = 1.0
	assert_eq(AssetTriageData.report_rows(bad)[5].text, "2 dropped from its base (1 fused to it) (5.90% of the area)",
		"and how many of them were fused to the model (#144)")
	bad = good.duplicate(true)
	bad.shadows.dropped = 0.0
	assert_eq(AssetTriageData.report_rows(bad)[5].text, "none dropped")
	bad.erase("shadows")
	assert_eq(AssetTriageData.report_rows(bad).size(), 5, "a report from before #143 has no Shadows row")
	var none := AssetTriageData.report_rows({})
	assert_eq(none.size(), 1)
	assert_string_contains(none[0].text, "no cleanup report")


# --- The scene ------------------------------------------------------------------


func test_the_tag_buttons_follow_the_vocabulary() -> void:
	var vocabulary: Dictionary = _read_json("review_tags.json")
	vocabulary.tags["rethink"] = {"action": "reroll", "note_required": false, "description": "Try again."}
	vocabulary.tags["cleanup:seams"] = {"action": "tally", "note_required": false, "description": "Seams."}
	_write_json("review_tags.json", vocabulary)
	var data := _data()
	var scene := await _scene(data)
	assert_eq(scene.tag_buttons.keys(), data.plain_tags(), "one button per tag that isn't a cleanup: tag")
	assert_true(scene.tag_buttons.has("rethink"), "a tag added to review_tags.json adds a button")
	assert_eq((scene.tag_buttons["rethink"] as Button).text, "RETHINK")
	var defects: Array[String] = []
	for i in scene.defect_picker.item_count:
		defects.append(scene.defect_picker.get_item_metadata(i))
	assert_eq(defects, data.tally_tags(), "the cleanup: tags are the defects to pick from")
	assert_true(defects.has("cleanup:seams"))
	for name: String in vocabulary.tags:
		assert_true(scene.tag_buttons.has(name) or defects.has(name), "%s can be given" % name)


func test_end_to_end_a_cleaned_model_tagged_keep_leaves_the_list() -> void:
	_make_glb(_path("assets/generated/two_images/brass_lantern_1.glb"))
	_make_glb(_path("assets/generated/two_images/brass_lantern_2.glb"))
	var scene := await _scene(_data())
	assert_eq(scene.keys, ["two_images/brass_lantern_1", "two_images/brass_lantern_2"] as Array[String])
	assert_eq(scene.current_key(), "two_images/brass_lantern_1")
	assert_not_null(scene.get_model(), "the model is shown")
	assert_eq(scene.lod_count, 2, "with both its LODs")
	var lod0: MeshInstance3D = scene.get_model().find_child("brass_lantern_1_LOD0", true, false)
	assert_true(lod0.visible, "LOD0 first")
	var material := lod0.material_override as ShaderMaterial
	assert_eq(material.shader, preload("res://scenes/world/painterly_prop.gdshader"), "in the painterly prop shader")
	var albedo := material.get_shader_parameter(&"albedo_texture") as Texture2D
	assert_not_null(albedo, "with the albedo the .glb references, beside it")
	if albedo != null:
		assert_true(albedo.get_image().get_pixel(1, 1).is_equal_approx(ALBEDO_COLOUR), "the albedo's colour")
	assert_not_null(material.get_shader_parameter(&"normal_texture"), "and its normal map")
	scene.show_lod(1)
	assert_false(lod0.visible, "L steps to the next LOD")
	scene.set_view(scene.FRONT)
	assert_eq(scene.get_camera().projection, Camera3D.PROJECTION_ORTHOGONAL, "the front view is straight on")
	scene.set_view(scene.ORBIT)
	assert_eq(scene.get_camera().projection, Camera3D.PROJECTION_PERSPECTIVE)
	assert_string_contains(scene.get_source_note().text, "No source image at ", "the missing image is named")

	(scene.tag_buttons["keep"] as Button).pressed.emit()
	await wait_process_frames(1)
	assert_eq(scene.get_problem_label().text, "")
	var verdicts: Dictionary = _read_json("tools/asset_reviews.json")["verdicts"]
	assert_eq(verdicts.get("two_images/brass_lantern_1", {}).get("tag"), "keep", "the file holds the verdict")
	assert_eq(scene.keys, ["two_images/brass_lantern_2"] as Array[String], "the model has left the list")
	assert_eq(scene.current_key(), "two_images/brass_lantern_2", "and the next one is shown")

	scene.set_show_triaged(true)
	assert_eq(scene.keys.size(), 2, "the filter lists the triaged model again")
	assert_eq(scene.current_key(), "two_images/brass_lantern_2", "the one shown stays shown")


func test_a_reprompt_needs_the_note_field() -> void:
	_make_glb(_path("assets/generated/two_images/brass_lantern_1.glb"))
	var scene := await _scene(_data())
	assert_string_contains(scene.give_verdict("reprompt"), "needs a note")
	assert_string_contains(scene.get_problem_label().text, "needs a note", "the refusal is shown")
	assert_eq(scene.keys.size(), 2, "nothing moved on")
	scene.note_field.text = "green panes"
	scene.in_source_toggle.button_pressed = true
	assert_eq(scene.give_verdict("reprompt"), "")
	var verdict: Dictionary = _read_json("tools/asset_reviews.json")["verdicts"]["two_images/brass_lantern_1"]
	assert_eq(verdict.note, "green panes")
	assert_true(verdict.in_source_image)
	assert_eq(scene.note_field.text, "", "the note is cleared for the next model")
	assert_false(scene.in_source_toggle.button_pressed)
	scene.defect_picker.select(1)
	assert_eq(scene.give_defect(), "")
	assert_eq(_read_json("tools/asset_reviews.json")["verdicts"]["two_images/brass_lantern_2"].tag,
		_data().tally_tags()[1], "Cleanup gives the defect picked")


func test_cleanup_needs_a_defect_picked_and_the_pick_clears_on_the_next_model() -> void:
	_make_glb(_path("assets/generated/two_images/brass_lantern_1.glb"))
	_make_glb(_path("assets/generated/two_images/brass_lantern_2.glb"))
	var scene := await _scene(_data())
	var picker: OptionButton = scene.defect_picker
	assert_eq(picker.selected, -1, "no defect is picked at the start")
	assert_eq(picker.text, scene.PICK_DEFECT, "the picker asks for one")
	assert_true(scene.cleanup_button.disabled, "Cleanup is off until a defect is picked")
	var before := FileAccess.get_file_as_string(_path("tools/asset_reviews.json"))
	assert_eq(scene.give_defect(), "no defect picked")
	assert_eq(FileAccess.get_file_as_string(_path("tools/asset_reviews.json")), before, "no verdict is written")
	assert_eq(scene.current_key(), "two_images/brass_lantern_1", "nothing moved on")

	var fragments := -1
	for i in picker.item_count:
		if picker.get_item_metadata(i) == "cleanup:fragments":
			fragments = i
	assert_gt(fragments, -1, "fragments is a defect to pick")
	picker.select(fragments)
	picker.item_selected.emit(fragments)
	assert_false(scene.cleanup_button.disabled, "a defect picked turns Cleanup on")
	scene.cleanup_button.pressed.emit()
	await wait_process_frames(1)
	assert_eq(_read_json("tools/asset_reviews.json")["verdicts"]["two_images/brass_lantern_1"].tag,
		"cleanup:fragments")
	assert_eq(scene.current_key(), "two_images/brass_lantern_2", "the next model is shown")
	assert_eq(picker.selected, -1, "with no defect picked")
	assert_eq(picker.text, scene.PICK_DEFECT)
	assert_true(scene.cleanup_button.disabled)

	picker.select(fragments)
	picker.item_selected.emit(fragments)
	scene.previous()
	assert_eq(scene.current_key(), "two_images/brass_lantern_2", "the only model left")
	scene.set_show_triaged(true)
	scene.select_model(0)
	assert_eq(scene.current_key(), "two_images/brass_lantern_1")
	assert_eq(picker.selected, -1, "moving to another model clears the pick")
	assert_true(scene.cleanup_button.disabled)


# --- The layout -----------------------------------------------------------------


func test_every_panel_fits_the_window_at_1280x720() -> void:
	await _check_fits(Vector2i(1280, 720))


func test_every_panel_fits_the_window_at_2560x1440() -> void:
	await _check_fits(Vector2i(2560, 1440))


## Shows the scene, with a long estimate and long report rows, in a window
## of [param size]; the Models, Verdict and Queue Estimate panels and the
## model view all lie inside it, and the panels' long lines wrap.
func _check_fits(size: Vector2i) -> void:
	_make_glb(_path("assets/generated/two_images/brass_lantern_1.glb"))
	_make_glb(_path("assets/generated/two_images/brass_lantern_2.glb"))
	DirAccess.make_dir_recursive_absolute(_path("asset_data/two_images"))
	Image.create(64, 64, false, Image.FORMAT_RGB8).save_png(_path("asset_data/two_images/brass_lantern_1.png"))
	var data := _data()
	data.queue_script = _path("no_such_dir/asset_queue.py")
	var holder := SubViewportContainer.new()
	var window := SubViewport.new()
	window.size = size
	holder.add_child(window)
	add_child_autofree(holder)
	var scene: Control = SCENE.instantiate()
	scene.data = data
	window.add_child(scene)
	await wait_process_frames(3)
	# The tallest the panels get: many models, a long estimate error.
	for i in 40:
		scene.get_list().add_row("model %d" % i, "batch")
	var long_line := "Applying would stop: two_images/brass_lantern_1: reprompt: the request is already queued. ".repeat(12)
	scene.get_estimate_error_label().text = long_line
	scene.get_problem_label().text = long_line
	await wait_process_frames(3)
	var bounds := Rect2(Vector2.ZERO, Vector2(size))
	var panels := {"Models": scene.get_list_window(), "Verdict": scene.get_verdict_window(),
		"Queue Estimate": scene.get_estimate_window(), "the model view": scene.find_child("View", true, false)}
	for name: String in panels:
		var rect: Rect2 = (panels[name] as Control).get_global_rect()
		assert_true(bounds.encloses(rect), "%s at %s is inside the %dx%d window" % [name, rect, size.x, size.y])
		assert_gt(rect.size.x, 0.0, "%s has room" % name)
	var error: Label = scene.get_estimate_error_label()
	assert_true(error.visible)
	assert_lte(error.get_global_rect().size.x, scene.get_estimate_window().get_global_rect().size.x,
		"the estimate's long line wraps inside its panel")
	assert_gt(error.get_line_count(), 1, "onto several lines")
	var models_rect: Rect2 = scene.get_list_window().get_global_rect()
	assert_lte(models_rect.end.y, bounds.end.y, "the long Models list scrolls instead of growing")


func test_the_source_image_is_shown_when_it_is_there() -> void:
	_make_glb(_path("assets/generated/two_images/brass_lantern_1.glb"))
	DirAccess.make_dir_recursive_absolute(_path("asset_data/two_images"))
	Image.create(8, 8, false, Image.FORMAT_RGB8).save_png(_path("asset_data/two_images/brass_lantern_1.png"))
	var scene := await _scene(_data())
	assert_eq(scene.get_source_note().text, "Source image")
	assert_not_null(scene.find_child("Source", true, false).texture)


# --- The estimate ---------------------------------------------------------------


func test_the_estimate_panel_shows_the_laptop_time() -> void:
	if not _has_python():
		pending("python3 is not available")
		return
	_write_json("asset_batches/queue.json", {"_comment": "", "requests": [{"id": "oak_stool", "kind": "prop",
		"prompt": "three-legged oak stool", "style": "painterly_v5", "framing": "prop_3q", "variants": 4,
		"seed": 100, "reason": "new", "source": "#135"}]})
	var data := _data()
	var scene := await _scene(data)
	var estimate: Dictionary = scene.last_estimate.get("estimate", {})
	assert_false(scene.last_estimate.has("error"), str(scene.last_estimate))
	assert_gt(float(estimate.get("laptop_hours", [0])[0]), 0.0, "a stool takes time")
	assert_true(scene.get_laptop_label().visible)
	assert_eq(scene.get_laptop_label().text, "Laptop on " + AssetTriageData.hours_text(estimate.laptop_hours))
	assert_false(scene.get_estimate_error_label().visible)

	# A verdict that queues a reroll shows what this triage adds.
	_make_glb(_path("assets/generated/two_images/brass_lantern_1.glb"))
	scene.reload()
	assert_eq(scene.give_verdict("reroll"), "")
	var triage: Dictionary = scene.last_estimate.estimate.triage
	assert_eq(triage.rerolls, 1.0, "the reroll is counted, not applied yet")
	assert_gt(float(triage.then.laptop_hours[1]), float(estimate.laptop_hours[1]), "and adds time")
	assert_string_contains(scene.find_child("Triage", true, false).text, "This triage adds 1 reroll and 0 reprompts")


## A keep on a model whose reroll waits in the queue withdraws it (#148):
## the panel says so before the verdict is applied.
func test_the_estimate_panel_shows_a_reroll_a_keep_withdraws() -> void:
	if not _has_python():
		pending("python3 is not available")
		return
	var request := {"id": "brass_lantern", "kind": "prop", "prompt": "a brass lantern", "style": "painterly_v5",
		"framing": "prop_3q", "variants": 2, "seed": 4202, "reason": "reroll",
		"source": "two_images/brass_lantern_1", "replaces": "two_images/brass_lantern"}
	_write_json("asset_batches/queue.json", {"_comment": "", "requests": [request]})
	_make_glb(_path("assets/generated/two_images/brass_lantern_1.glb"))
	var scene := await _scene(_data())
	assert_eq(scene.give_verdict("keep"), "")
	var triage: Dictionary = scene.last_estimate.estimate.triage
	assert_eq(triage.withdrawals, 1.0, str(triage))
	assert_eq(triage.then.ready, 0.0, "nothing is left to make")
	assert_string_contains(scene.find_child("Triage", true, false).text,
		"This triage adds 0 rerolls and 0 reprompts, and withdraws 1 waiting request")


func test_the_estimate_panel_shows_the_error_when_the_script_fails() -> void:
	var data := _data()
	data.queue_script = _path("no_such_dir/asset_queue.py")
	var scene := await _scene(data)
	assert_true(scene.last_estimate.has("error"))
	assert_true(scene.get_estimate_error_label().visible, "the error is shown")
	assert_false(scene.get_laptop_label().visible, "not a number")
	assert_string_contains(scene.get_estimate_error_label().text, "The estimate failed: ")
	data.python = "no_such_python3"
	scene.refresh_estimate()
	assert_true(scene.get_estimate_error_label().visible)
	assert_false(scene.get_laptop_label().visible)


# --- With Blender -----------------------------------------------------------------


func test_end_to_end_on_a_model_the_cleanup_made() -> void:
	if not _has_blender():
		pending("Blender is not installed (it is a build-time tool, not a gate)")
		return
	var raw := _path("raw")
	var made := _run([ProjectSettings.globalize_path(RUN_SH), ProjectSettings.globalize_path(SAMPLE),
		"--out", raw.path_join("sample_box_1.glb"), "--shape", "box"])
	assert_eq(made[0], 0, made[1])
	var out := _path("assets/generated/cleanup_sample")
	var cleaned := _run([ProjectSettings.globalize_path(RUN_SH), ProjectSettings.globalize_path(CLEANUP),
		"--batch", ProjectSettings.globalize_path(CLEANUP_SAMPLE), "--in", raw, "--out", out, "--only", "sample_box_1"])
	assert_eq(cleaned[0], 0, cleaned[1])
	var assets := {}
	for suffix in SUFFIXES:
		assets["res://assets/generated/cleanup_sample/sample_box_1" + suffix] = {"tool": CLEANUP, "status": "draft",
			"batch": "cleanup_sample", "id": "sample_box", "variant": 1, "image_sha256": "ab".repeat(32)}
	_write_json("tools/asset_manifest.json", {"_comment": "", "assets": assets, "hand_made": []})
	var scene := await _scene(_data())
	assert_eq(scene.keys, ["cleanup_sample/sample_box_1"] as Array[String])
	assert_not_null(scene.get_model(), "the cleaned box is shown")
	assert_eq(scene.lod_count, 3, "LOD0 to LOD2")
	var lod0: MeshInstance3D = scene.get_model().find_child("sample_box_1_LOD0", true, false)
	var material := lod0.material_override as ShaderMaterial
	assert_not_null(material.get_shader_parameter(&"albedo_texture"), "with its albedo, from beside the .glb")
	assert_not_null(material.get_shader_parameter(&"normal_texture"), "and its normal map")
	var rows: Array[Dictionary] = scene.get_number_rows()
	var labels := rows.map(func(row: Dictionary) -> String: return row.label)
	assert_eq(labels, ["Triangles", "Error", "Lean", "Oval", "Fragments", "Shadows"],
		"the numbers come from the cleanup_report.json the cleanup kept beside it")
	assert_eq(rows[5].text, "none dropped", "the box cast no shadow (#143)")
	for row in rows:
		assert_false(row.flagged, "%s: %s is within its bound" % [row.label, row.text])
	assert_eq(rows[3].text, "not rounded up", "a container is squared up, not rounded up")

	(scene.tag_buttons["keep"] as Button).pressed.emit()
	await wait_process_frames(1)
	assert_eq(_read_json("tools/asset_reviews.json")["verdicts"]["cleanup_sample/sample_box_1"].tag, "keep")
	assert_eq(scene.keys, [] as Array[String], "the model has left the list")
	assert_null(scene.get_model())


func _run(argv: Array) -> Array:
	var args := PackedStringArray()
	for item: String in argv:
		args.append(item)
	var output := []
	var code := OS.execute(args[0], args.slice(1), output, true)
	return [code, "".join(output)]

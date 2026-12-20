class_name CleanupTest
extends GutTest
## Base class for the tests of tools/blender/cleanup_generated.py
## (docs/ASSET_PIPELINE.md, "The cleanup"), which turns the AI asset
## pipeline's raw models into game assets, one Blender worker per model:
## a scratch directory, emptied before each test, and helpers that run the
## tools and read the models they write.
##
## - test_cleanup_generated.gd: what the run does around the workers, with a
##   fake one, so without Blender (and in CI).
## - test_cleanup_props.gd, test_cleanup_shapes.gd, test_cleanup_shadows.gd,
##   test_cleanup_garments.gd and test_cleanup_busts.gd: the real cleanup of
##   tools/blender/sample_dense_glb.py's models, skipped when Blender is not
##   installed. They take minutes in all, so they are separate scripts, which
##   tools/run_tests.py can run in different shards (#181).
##
## The file name has no "test_" prefix, so GUT does not run it as a test.

const CLEANUP := "res://tools/blender/cleanup_generated.py"
const SAMPLE := "res://tools/blender/sample_dense_glb.py"
const RUN_SH := "res://tools/blender/run.sh"
const BATCH := "res://tests/fixtures/asset_batches/cleanup_sample.json"
const SCRATCH := "user://test_cleanup_generated/"
## The files of a cleaned model, beside one another: <id>_<n> and these.
const SUFFIXES: Array[String] = [".glb", "_albedo.png", "_normal.png", "_condition.png"]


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


func _report() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_scratch("report.json")))
	return parsed if parsed is Dictionary else {}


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

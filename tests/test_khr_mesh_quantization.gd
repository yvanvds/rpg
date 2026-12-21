extends GutTest
## KhrMeshQuantization (scripts/gltf/khr_mesh_quantization.gd; #211;
## docs/DESIGN.md, "Hair and beards"): Godot refuses a glTF file that
## requires KHR_mesh_quantization unless an extension claims it, and reads
## one once it is registered. The editor plugin that registers it for the
## import is enabled in project.godot. The procedural hair's files are such
## files, and the game wears them (tests/assets/test_long_hair.gd), so the import
## took them.

const STYLE := "res://assets/hair/hair_side_braid.glb"
const PLUGIN := "res://addons/khr_mesh_quantization/plugin.cfg"


func after_all() -> void:
	# Other scripts in this process may read such files.
	KhrMeshQuantization.ensure_registered()


func _read(path: String) -> Error:
	var state := GLTFState.new()
	return GLTFDocument.new().append_from_file(ProjectSettings.globalize_path(path), state)


func test_it_claims_the_extension_and_registers_once() -> void:
	var first := KhrMeshQuantization.ensure_registered()
	assert_eq(first._get_supported_extensions(), PackedStringArray(["KHR_mesh_quantization"]))
	assert_same(KhrMeshQuantization.ensure_registered(), first, "registered once")


func test_without_it_godot_refuses_a_quantized_file_and_with_it_reads_it() -> void:
	KhrMeshQuantization.unregister()
	assert_ne(_read(STYLE), OK, "refused without the extension")
	var claimed := false
	for error in get_errors():
		if error.contains_text("KHR_mesh_quantization"):
			claimed = true
		error.handled = true
	assert_true(claimed, "Godot names the extension it is missing")
	KhrMeshQuantization.ensure_registered()
	assert_eq(_read(STYLE), OK, "read with it")


func test_the_import_plugin_is_enabled() -> void:
	var enabled: PackedStringArray = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
	assert_has(enabled, PLUGIN, "project.godot enables the plugin")
	var config := ConfigFile.new()
	assert_eq(config.load(PLUGIN), OK)
	var script: Script = load(PLUGIN.get_base_dir().path_join(config.get_value("plugin", "script", "")))
	assert_not_null(script, "the plugin's script loads")
	if script != null:
		assert_eq(script.get_instance_base_type(), &"EditorPlugin")

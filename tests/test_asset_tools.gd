extends GutTest
## The rules the asset tools share (tools/asset_manifest.gd and its Python
## twin tools/blender/asset_manifest.py; docs/DESIGN.md, "Asset
## lifecycle"): a run without a target builds only missing or draft
## assets, an approved asset is not overwritten without --force, and a run
## lists what it wrote in the manifest as a draft. And the GDScript tools
## name their assets as the manifest lists them.

const AssetManifest := preload("res://tools/asset_manifest.gd")
const GenerateProps := preload("res://tools/generate_props.gd")
const RenderItemIcons := preload("res://tools/render_item_icons.gd")
const WorldDataScript := preload("res://scripts/world/world_data.gd")

## Files that exist (any committed ones do) and one that doesn't.
const ON_DISK_A := "res://assets/mossbrook_items/cog.glb"
const ON_DISK_B := "res://assets/mossbrook_items/gadget.glb"
const ON_DISK_C := "res://assets/mossbrook_items/food.glb"
const MISSING := "res://assets/mossbrook_items/not_built_yet.glb"
const SCRATCH := "user://test_asset_tools_manifest.json"

var _manifest: RefCounted


func before_each() -> void:
	_manifest = AssetManifest.new()
	_manifest.path = SCRATCH
	_manifest.comment = "a test manifest"
	_manifest.assets = {
		ON_DISK_A: {"tool": "res://tools/generate_props.gd", "status": AssetManifest.APPROVED},
		ON_DISK_B: {"tool": "res://tools/generate_props.gd", "status": AssetManifest.DRAFT},
	}


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))


func _plan(owned: Dictionary, targets: Array = [], all := false, force := false) -> Dictionary:
	return _manifest.plan(owned, targets, all, force)


# --- Status ---------------------------------------------------------------------


func test_status_reads_the_entry() -> void:
	assert_eq(_manifest.status(ON_DISK_A), AssetManifest.APPROVED)
	assert_eq(_manifest.status(ON_DISK_B), AssetManifest.DRAFT)
	assert_eq(_manifest.status(ON_DISK_C), "", "an unlisted file has no status")


func test_an_asset_needs_building_when_a_file_is_missing_unlisted_or_draft() -> void:
	assert_false(_manifest.needs_build([ON_DISK_A]), "approved and on disk")
	assert_true(_manifest.needs_build([ON_DISK_B]), "a draft")
	assert_true(_manifest.needs_build([ON_DISK_C]), "not in the manifest")
	assert_true(_manifest.needs_build([MISSING]), "not on disk")
	_manifest.assets[MISSING] = {"tool": "res://tools/generate_props.gd", "status": AssetManifest.APPROVED}
	assert_true(_manifest.needs_build([MISSING]), "approved, but not on disk")
	assert_true(_manifest.needs_build([ON_DISK_A, ON_DISK_B]), "one of its files is a draft")


# --- Arguments ------------------------------------------------------------------


func test_parse_args() -> void:
	var parsed := AssetManifest.parse_args(PackedStringArray(["--only", "a", "--only=b", "--force"]))
	assert_eq(parsed.targets, ["a", "b"])
	assert_true(parsed.force)
	assert_false(parsed.all)
	assert_eq(parsed.errors, [])
	parsed = AssetManifest.parse_args(PackedStringArray(["--all", "--bogus", "--only"]))
	assert_true(parsed.all)
	assert_eq(parsed.errors, ["--bogus", "--only"], "an unknown argument, and --only without an id")


# --- Which assets a run builds --------------------------------------------------


func test_without_a_target_only_missing_or_draft_assets_are_built() -> void:
	var owned := {"approved": [ON_DISK_A], "draft": [ON_DISK_B], "unlisted": [ON_DISK_C], "missing": [MISSING]}
	var result := _plan(owned)
	assert_eq(result.build, ["draft", "unlisted", "missing"])
	assert_eq(result.refused, [])
	assert_eq(result.unknown, [])


func test_without_a_target_and_nothing_to_do_nothing_is_built() -> void:
	var result := _plan({"approved": [ON_DISK_A]})
	assert_eq(result.build, [])
	assert_eq(result.refused, [])


func test_a_named_asset_is_built_and_no_other() -> void:
	var result := _plan({"draft": [ON_DISK_B], "missing": [MISSING]}, ["draft"])
	assert_eq(result.build, ["draft"])


func test_a_named_approved_asset_is_refused_without_force() -> void:
	var owned := {"approved": [ON_DISK_A], "draft": [ON_DISK_B]}
	var result := _plan(owned, ["approved", "draft"])
	assert_eq(result.refused, ["approved"])
	assert_eq(result.build, ["draft"], "the plan lists it, but select() stops the whole run")
	result = _plan(owned, ["approved"], false, true)
	assert_eq(result.build, ["approved"], "--force builds it")
	assert_eq(result.refused, [])


func test_all_names_every_asset_and_still_guards_the_approved_ones() -> void:
	var owned := {"approved": [ON_DISK_A], "draft": [ON_DISK_B]}
	assert_eq(_plan(owned, [], true).refused, ["approved"])
	assert_eq(_plan(owned, [], true, true).build, ["approved", "draft"])


func test_an_asset_with_one_approved_file_is_guarded_even_without_a_target() -> void:
	# A gear piece whose fitted files are approved but whose new modelled
	# file is missing: building it would overwrite the approved ones.
	var result := _plan({"piece": [ON_DISK_A, MISSING]})
	assert_eq(result.refused, ["piece"])
	assert_eq(result.build, [])


func test_an_unknown_target_is_reported() -> void:
	var result := _plan({"draft": [ON_DISK_B]}, ["draft", "nope"])
	assert_eq(result.unknown, ["nope"])


func test_select_stops_the_run_on_a_refusal_or_an_unknown_target() -> void:
	var owned := {"approved": [ON_DISK_A], "draft": [ON_DISK_B]}
	assert_null(_manifest.select("test", owned, PackedStringArray(["--only", "approved"])))
	assert_null(_manifest.select("test", owned, PackedStringArray(["--only", "nope"])))
	assert_null(_manifest.select("test", owned, PackedStringArray(["--bogus"])))
	assert_eq(_manifest.select("test", owned, PackedStringArray()), ["draft"])
	assert_eq(_manifest.select("test", owned, PackedStringArray(["--only", "approved", "--force"])), ["approved"])


# --- Recording what a run wrote -------------------------------------------------


func test_record_lists_new_files_as_drafts_and_keeps_every_status() -> void:
	assert_eq(_manifest.record([ON_DISK_A, ON_DISK_B, ON_DISK_C], "res://tools/generate_props.gd"), OK)
	assert_eq(_manifest.status(ON_DISK_A), AssetManifest.APPROVED, "an approved file stays approved")
	assert_eq(_manifest.status(ON_DISK_B), AssetManifest.DRAFT)
	assert_eq(_manifest.assets[ON_DISK_C], {"tool": "res://tools/generate_props.gd", "status": AssetManifest.DRAFT})
	var written: RefCounted = AssetManifest.open(SCRATCH)
	assert_eq(written.assets, _manifest.assets, "the manifest was written")


func test_record_does_not_write_when_nothing_is_new() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	_manifest.record([ON_DISK_A], "res://tools/generate_props.gd")
	assert_false(FileAccess.file_exists(SCRATCH))


func test_record_sets_details_such_as_provenance_and_keeps_every_status() -> void:
	var source := {"batch": "hair_01", "id": "crop", "variant": 2, "image_sha256": "ab".repeat(32)}
	assert_eq(_manifest.record([ON_DISK_A, ON_DISK_C], "res://tools/blender/cleanup_generated.py", source), OK)
	assert_eq(_manifest.status(ON_DISK_A), AssetManifest.APPROVED, "details never change a status")
	assert_eq(_manifest.assets[ON_DISK_A]["image_sha256"], "ab".repeat(32))
	assert_eq(_manifest.assets[ON_DISK_C]["variant"], 2)
	assert_eq(_manifest.assets[ON_DISK_C]["tool"], "res://tools/blender/cleanup_generated.py")


func test_an_entry_with_provenance_is_written_as_the_python_twin_writes_it() -> void:
	# cleanup_generated.py (through tools/blender/asset_manifest.py) writes
	# the variant as a whole number; Godot's JSON reads it as a float, and
	# must write it back unchanged.
	var text := ("{\n\t\"_comment\": \"c\",\n\t\"assets\": {\n\t\t\"res://assets/generated/hair_01/crop_2.glb\": "
		+ "{\"tool\": \"res://tools/blender/cleanup_generated.py\", \"status\": \"draft\", \"batch\": \"hair_01\", "
		+ "\"id\": \"crop\", \"image_sha256\": \"%s\", \"variant\": 2}\n\t},\n\t\"hand_made\": [\n\n\t]\n}\n") % "ab".repeat(32)
	var file := FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	assert_eq(AssetManifest.open(SCRATCH).to_text(), text)


func test_the_manifest_is_written_as_it_is_committed() -> void:
	var committed := FileAccess.get_file_as_string(AssetManifest.PATH)
	assert_eq(AssetManifest.open().to_text(), committed,
		"writing the committed manifest gives the same text, so a tool's record() changes only its lines")


func test_the_python_twin_agrees() -> void:
	# tools/blender/asset_manifest.py run on its own checks the same rules
	# and that it writes the committed manifest as it is.
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-I",
		ProjectSettings.globalize_path("res://tools/blender/asset_manifest.py")]), output, true)
	if code == -1 or (code == 127):
		pending("python3 is not available")
		return
	assert_eq(code, 0, "tools/blender/asset_manifest.py: %s" % "".join(output))


# --- The tools' assets ----------------------------------------------------------


## Every file [param owned] names is in the manifest, made by [param tool].
func _assert_listed(owned: Dictionary, tool: String) -> void:
	var manifest: RefCounted = AssetManifest.open()
	assert_gt(owned.size(), 0, "%s owns assets" % tool)
	for id: String in owned:
		for file: String in owned[id]:
			var entry: Dictionary = manifest.assets.get(file, {})
			assert_eq(entry.get("tool", ""), tool, "%s (asset %s) is in the manifest, made by %s" % [file, id, tool])


func test_generate_props_names_each_model_by_its_file() -> void:
	var owned := GenerateProps.models()
	assert_eq(owned["amulet"], ["res://assets/mossbrook_items/amulet.glb"])
	assert_eq(owned["boiler"], ["res://assets/mossbrook_props/boiler.glb"])
	_assert_listed(owned, "res://tools/generate_props.gd")


func test_render_item_icons_names_each_icon_by_its_file() -> void:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var icon_paths := []
	for entry in world.base_types.values() + world.materials.values():
		icon_paths.append(entry.icon)
	var owned := RenderItemIcons.icons(icon_paths)
	assert_eq(owned["amulet"], ["res://assets/mossbrook_items/icons/amulet.png",
		"res://assets/mossbrook_items/icons/amulet_mask.png"])
	assert_eq(owned["sword"], ["res://assets/gear/icons/sword.png", "res://assets/gear/icons/sword_mask.png"])
	_assert_listed(owned, "res://tools/render_item_icons.gd")
	var as_names := RenderItemIcons._targets_as_names(PackedStringArray([
		"--icon=res://assets/gear/icons/sword.png", "--only", "res://assets/mossbrook_items/icons/amulet.png",
		"--only", "cog"]), owned)
	assert_eq(as_names, PackedStringArray(["--only=sword", "--only", "amulet", "--only", "cog"]),
		"an icon may be named by its path")


func test_render_item_icons_refuses_two_icons_of_one_name() -> void:
	var owned := RenderItemIcons.icons(["res://a/icons/x.png", "res://b/icons/x.png"])
	assert_eq(owned, {})
	assert_push_error("two icons are named x")

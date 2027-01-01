extends GutTest
## The check by hand (tools/check_asset.gd and tools/asset_checks.gd; #269;
## docs/design/assets.md): on a gear piece, a hairstyle and a prop it finds
## nothing wrong, and it finds what is wrong with one broken on purpose. Its
## command line names the assets, and its exit code says how it went.
##
## This tests the tool, on one asset of a kind: the assets themselves are
## checked with it, by hand, and not here.

const CheckAsset := preload("res://tools/check_asset.gd")
const Checks := preload("res://tools/asset_checks.gd")
const TOOL := "tools/check_asset.gd"
const SCRATCH := "user://test_check_asset/"
const PROP := "res://assets/mossbrook_props/boiler.glb"
const ITEM := "res://assets/mossbrook_items/cog.glb"
const PIECE := "leather_jerkin"
## One that has nothing to report on any race.
const CLEAN_PIECE := "silk_camisole"
const STYLE := "hair_topknot"


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


func _report() -> Checks.Report:
	return Checks.Report.new()


## A box [param size] metres wide standing on y = 0, its faces wound to face in
## when [param inside_out], as a model of one surface.
func _box(size := 0.5, inside_out := false, tint := true) -> Node3D:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	var arrays := box.get_mesh_arrays()
	if inside_out:
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		indices.reverse()
		arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.resource_name = ItemVisuals.TINT_MATERIAL if tint else "brass"
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position.y = size / 2.0
	var root := Node3D.new()
	root.add_child(instance)
	autofree(root)
	return root


## [param mesh]'s copy with every vertex moved by [param move] (vertex, normal)
## -> vertex, its shapes and skin weights kept.
func _moved(mesh: ArrayMesh, move: Callable, lods := {}) -> ArrayMesh:
	var out := ArrayMesh.new()
	for shape in mesh.get_blend_shape_count():
		out.add_blend_shape(mesh.get_blend_shape_name(shape))
	out.blend_shape_mode = mesh.blend_shape_mode
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		vertices[i] = move.call(vertices[i], arrays[Mesh.ARRAY_NORMAL][i])
	arrays[Mesh.ARRAY_VERTEX] = vertices
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, mesh.surface_get_blend_shape_arrays(0), lods)
	out.surface_set_material(0, mesh.surface_get_material(0))
	return out


# --- Props and items ------------------------------------------------------------


func test_a_prop_passes_and_one_that_floats_or_is_inside_out_fails() -> void:
	var report := _report()
	await CheckAsset.check(PROP, "prop", {}, self, report)
	assert_eq(report.problems, [] as Array[String], "the boiler")
	assert_string_contains("\n".join(report.notes), "triangles")

	var floating := Checks.load_model(PROP)
	floating.get_child(0).position.y += 0.2
	report = _report()
	Checks.prop(floating, report)
	floating.free()
	assert_string_contains("\n".join(report.problems), "does not stand on the ground")

	report = _report()
	Checks.prop(_box(0.5, true), report)
	assert_string_contains("\n".join(report.problems), "12 of its 12 faces are wound against their normals")
	report = _report()
	Checks.prop(_box(0.5, true), report, true, Checks.SLIVER)
	assert_eq(report.problems.size(), 1, "nor may a farm thing's faces that one can see")
	report = _report()
	Checks.prop(_box(0.01, true), report, true, Checks.SLIVER)
	assert_eq(report.problems, [] as Array[String], "only its slivers")
	assert_string_contains("\n".join(report.notes), "12 faces under 1 cm2")
	report = _report()
	Checks.prop(autofree(Node3D.new()), report)
	assert_eq(report.problems, ["it has no faces"] as Array[String])

	var bush := _box()
	bush.get_child(0).position.y -= 0.05
	report = _report()
	Checks.prop(bush, report, true)
	assert_eq(report.problems, [] as Array[String], "a bush may sink in a little")
	report = _report()
	Checks.prop(bush, report)
	assert_eq(report.problems.size(), 1, "nothing else may")


func test_an_item_passes_and_a_bad_one_fails() -> void:
	var report := _report()
	await CheckAsset.check(ITEM, "item", {}, self, report)
	assert_eq(report.problems, [] as Array[String], "the cog")
	report = _report()
	Checks.item(_box(3.0, false, false), report)
	var problems := "\n".join(report.problems)
	assert_string_contains(problems, "it is 3.00 m long")
	assert_string_contains(problems, "0 surfaces named \"tint\"")
	# A smaller box's bottom lies in the bigger one's.
	var clashing := _box(0.5)
	var smaller := _box(0.3, false, false)
	var part := smaller.get_child(0)
	smaller.remove_child(part)
	clashing.add_child(part)
	report = _report()
	Checks.item(clashing, report)
	assert_string_contains("\n".join(report.problems), "faces of different colours lie in each other")


# --- What is worn on the base body --------------------------------------------------


func test_a_gear_piece_passes_and_a_broken_one_fails() -> void:
	var path := GearPiece.GEAR_DIR + CLEAN_PIECE + ".glb"
	var report := _report()
	await CheckAsset.check(path, "gear", {}, self, report)
	assert_eq(report.problems, [] as Array[String], CLEAN_PIECE)

	var sidecar := Checks.read_json(GearPiece.GEAR_DIR + CLEAN_PIECE + ".json")
	var tight := GearPiece.from_dict(sidecar)
	tight._mesh = _moved(tight.get_mesh(), func(v: Vector3, n: Vector3) -> Vector3: return v - n * 0.03)
	report = _report()
	await Checks.gear(tight, sidecar, self, report)
	assert_string_contains("\n".join(report.problems), "the body shows through it", "3 cm too tight")

	sidecar.zones = ["wings"]
	report = _report()
	await Checks.gear(GearPiece.from_dict(sidecar), sidecar, self, report)
	assert_eq(report.problems.size(), 1)
	assert_string_contains(report.problems[0], "its sidecar is not valid: unknown body zone \"wings\"")


func test_underwear_that_comes_through_a_chest_piece_fails() -> void:
	var sidecar := Checks.read_json(GearPiece.GEAR_DIR + "linen_drawers.json")
	var wide := GearPiece.from_dict(sidecar)
	wide._mesh = _moved(wide.get_mesh(), func(v: Vector3, n: Vector3) -> Vector3: return v + n * 0.03)
	var report := _report()
	await Checks.gear(wide, sidecar, self, report, [GearPiece.find(PIECE)] as Array[GearPiece])
	assert_string_contains("\n".join(report.problems), "the underwear shows through %s" % PIECE, "3 cm too wide (#300)")


func test_a_sleeve_too_thick_for_a_jerkin_fails() -> void:
	var sidecar := Checks.read_json(GearPiece.GEAR_DIR + "wool_shirt.json")
	var thick := GearPiece.from_dict(sidecar)
	thick._mesh = _moved(thick.get_mesh(), func(v: Vector3, n: Vector3) -> Vector3: return v + n * 0.012)
	var report := _report()
	await Checks.gear(thick, sidecar, self, report, [GearPiece.find(PIECE)] as Array[GearPiece])
	assert_string_contains("\n".join(report.problems), "the underwear shows through %s" % PIECE, "1.2 cm too thick")


func test_a_weapon_passes_and_one_too_long_fails() -> void:
	var report := _report()
	await CheckAsset.check(GearPiece.GEAR_DIR + "sword.glb", "gear", {}, self, report)
	assert_eq(report.problems, [] as Array[String], "the sword")
	var sidecar := Checks.read_json(GearPiece.GEAR_DIR + "sword.json")
	var long := GearPiece.from_dict(sidecar)
	# As thick as a leg.
	long._mesh = _moved(long.get_mesh(), func(v: Vector3, _n: Vector3) -> Vector3: return v * Vector3(12.0, 1.0, 3.0))
	report = _report()
	await Checks.gear(long, sidecar, self, report)
	assert_string_contains("\n".join(report.problems), "goes through the body")


func test_a_hairstyle_passes_and_a_broken_one_fails() -> void:
	var path := HairStyle.HAIR_DIR + STYLE + ".glb"
	var report := _report()
	await CheckAsset.check(path, "hair", {}, self, report)
	assert_eq(report.problems, [] as Array[String], STYLE)

	var sidecar := Checks.read_json(HairStyle.HAIR_DIR + STYLE + ".json")
	var broken := HairStyle.from_dict(sidecar)
	broken.get_mesh()
	broken._meshes[0] = _moved(broken._meshes[0], func(v: Vector3, _n: Vector3) -> Vector3: return v - Vector3(0, 0.03, 0))
	# As Godot's import does by default: LOD2 thinned out further, to a triangle.
	broken._meshes[2] = _moved(broken._meshes[2], func(v: Vector3, _n: Vector3) -> Vector3: return v,
			{0.01: PackedInt32Array([0, 1, 2])})
	broken.lods[1] += 10
	report = _report()
	Checks.hair(broken, sidecar, [] as Array[GearPiece], self, report)
	var problems := "\n".join(report.problems)
	assert_string_contains(problems, "of LOD0 lies inside the body", "3 cm too low")
	assert_false(problems.contains("of LOD2"), "its other levels are in place")
	assert_string_contains(problems, "LOD2 has levels of detail of Godot's own")
	assert_false(problems.contains("LOD1 has levels"), "the import makes none")
	assert_string_contains(problems, "LOD1 has 2384 triangles, its sidecar says 2394")

	sidecar.erase("shade")
	report = _report()
	Checks.hair(HairStyle.from_dict(sidecar), sidecar, [] as Array[GearPiece], self, report)
	assert_eq(report.problems.size(), 1)
	assert_string_contains(report.problems[0], "its sidecar is not valid")


# --- Trees ----------------------------------------------------------------------


## #429: it takes all but its ivy from the species that it is "like".
func test_a_tree_that_is_like_another_passes_and_one_without_a_material_or_its_collider_fails() -> void:
	const TREE := "res://assets/trees/oak_broad_ivy.scn"
	var own := Checks.read_json("res://data/trees/oak_broad_ivy.json")
	assert_true(own.has("like") and not own.has("bark_material"), "a species that needs the other one")
	var report := _report()
	await CheckAsset.check(TREE, "tree", {}, self, report)
	assert_eq(report.problems, [] as Array[String], "the oak with ivy")

	var data: Dictionary = CheckAsset.GenerateTrees.species_data("res://data/trees/oak_broad_ivy.json").data
	var broken := Checks.load_model(TREE)
	var collision := broken.get_node("Collision")
	broken.remove_child(collision)
	collision.free()
	var instance := broken.find_children("*_LOD0", "MeshInstance3D", false, false)[0] as MeshInstance3D
	var mesh := instance.mesh.duplicate() as ArrayMesh
	mesh.surface_set_material(mesh.surface_find_by_name("ivy"), null)
	instance.mesh = mesh
	report = _report()
	Checks.tree(broken, data, report)
	broken.free()
	assert_eq(report.problems, [
		"LOD0 does not link its species' materials (\"\")",
		"LOD0 has nothing of %s" % own.ivy.material,
		"it has a trunk collider only with collision_max_height",
	] as Array[String])


## A tree with a box for each level of detail and each of [param materials].
func _boxes_tree(materials: Array[String]) -> Node3D:
	var root := Node3D.new()
	for lod in 3:
		var mesh := ArrayMesh.new()
		for material in materials:
			var box := BoxMesh.new()
			box.subdivide_width = 2 - lod
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
			mesh.surface_set_material(mesh.get_surface_count() - 1, load(material))
		var instance := MeshInstance3D.new()
		instance.name = "Sample_LOD%d" % lod
		instance.mesh = mesh
		root.add_child(instance)
	return root


## #437: what hangs from its branches (#412) is a list, each with its own material.
func test_a_tree_with_moss_and_vines_passes_and_one_without_its_vines_fails() -> void:
	const BARK := "res://assets/trees/oak_bark.tres"
	const MOSS := "res://assets/trees/hanging_moss.tres"
	const VINES := "res://assets/trees/hanging_vines.tres"
	var data := {"bark_material": BARK, "hangs": [{"material": MOSS}, {"material": VINES}]}
	var sound := _boxes_tree([BARK, MOSS, VINES])
	var report := _report()
	Checks.tree(sound, data, report)
	sound.free()
	assert_eq(report.problems, [] as Array[String], "with both")

	var bare := _boxes_tree([BARK, MOSS])
	report = _report()
	Checks.tree(bare, data, report)
	bare.free()
	assert_eq(report.problems, ["LOD0 has nothing of %s" % VINES] as Array[String])


# --- The other kinds ----------------------------------------------------------------


func test_a_generated_model_is_held_to_its_batch() -> void:
	var path := "res://assets/generated/test3d_02/vest_ghost_1.glb"
	var entry: Dictionary = CheckAsset.AssetManifest.open().assets[path]
	var report := _report()
	await CheckAsset.check(path, "generated", entry, self, report)
	assert_eq(report.problems, [] as Array[String], "the vest")
	var wanted := Checks.batch_asset(entry)
	assert_eq([wanted.id, int(wanted.triangles)], ["vest_ghost", 8000], "its batch's entry, with its kind's ceiling")
	wanted.merge({"triangles": 500, "size_m": 2.0, "origin": "center"}, true)
	var model := Checks.load_model(path)
	report = _report()
	Checks.generated_model(model, wanted, report)
	model.free()
	var problems := "\n".join(report.problems)
	for part: String in ["LOD0 has 930 triangles, at most 500", "its longest side is 0.60 m, not 2.00 m"]:
		assert_string_contains(problems, part)
	# Approved without the owner's keep.
	report = _report()
	Checks._kept({"batch": "test3d_02", "id": "vest_ghost", "variant": 9}, report)
	assert_string_contains("\n".join(report.problems), "test3d_02/vest_ghost_9 has no applied keep")


func test_pictures_and_the_base_body_are_checked() -> void:
	var grey := Image.create(64, 64, false, Image.FORMAT_RGB8)
	grey.fill(Color(0.5, 0.5, 0.5))
	var report := _report()
	Checks.icon(grey, grey, false, report)
	assert_eq(report.problems, [] as Array[String], "an item's mask has one channel")
	Checks.icon(grey, grey, true, report)
	Checks.icon(grey, null, false, report)
	Checks.portrait(grey, report)
	assert_eq(report.problems.size(), 3, "a worn piece's mask, a missing one, and a portrait too small")
	report = _report()
	Checks.base_body({"accessors": [{"sparse": {"indices": {"byteOffset": 0}, "values": {}}}]}, report)
	assert_eq(report.problems, ["1 sparse parts have no byteOffset"] as Array[String])
	var import := ConfigFile.new()
	import.set_value("params", "mipmaps/generate", true)
	report = _report()
	Checks.tree_texture(import, false, report)
	assert_eq(report.problems, [] as Array[String], "a tile")
	Checks.tree_texture(import, true, report)
	assert_eq(report.problems.size(), 1, "a cut-out that loses its coverage")


func test_a_ground_texture_runs_on_over_its_edges() -> void:
	var good := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var bad := good.duplicate() as Image
	for y in 64:
		for x in 64:
			var wave := 0.5 + 0.2 * sin(TAU * x / 64.0) + 0.2 * sin(TAU * y / 64.0)
			good.set_pixel(x, y, Color(wave, wave, wave, wave))
			bad.set_pixel(x, y, Color(x / 63.0, x / 63.0, x / 63.0))
	good.generate_mipmaps()
	var report := _report()
	Checks.ground_texture(good, good, report)
	assert_eq(report.problems, [] as Array[String])
	report = _report()
	Checks.ground_texture(bad, good, report)
	for problem: String in ["without mipmaps", "a seam", "no heights"]:
		assert_true(report.problems.any(func(found: String) -> bool: return found.contains(problem)), "%s: %s" % [problem, report.problems])


# --- The command line ---------------------------------------------------------------


func test_it_reads_its_command_line() -> void:
	var options := CheckAsset.parse_args(PackedStringArray(["--only", "cap", "--only=boiler", "--worn"]))
	assert_eq([options.error, options.only, options.worn], ["", ["cap", "boiler"] as Array[String], true])
	for bad: Array in [[], ["--only"], ["--all"]]:
		assert_ne(CheckAsset.parse_args(PackedStringArray(bad)).error, "", "%s" % [bad])


func test_it_finds_an_asset_by_its_name_and_what_is_worn() -> void:
	var assets := {
		"res://assets/gear/cap.glb": {}, "res://assets/gear/cap.json": {}, "res://assets/gear/src/cap.glb": {},
		"res://assets/gear/icons/cap.png": {}, "res://assets/gear/icons/cap_mask.png": {},
		"res://assets/hair/hair_x.glb": {}, "res://assets/hair/hair_strands.png": {},
		"res://assets/generated/b_01/jar_2.glb": {"id": "jar"},
		"res://assets/farm/rack.scn": {},
	}
	var options := {"only": ["cap"] as Array[String], "worn": false}
	assert_eq(CheckAsset.select(assets, options).files,
			{"res://assets/gear/cap.glb": "gear", "res://assets/gear/icons/cap.png": "icon"}, "the piece and its icon")
	options.only = ["res://assets/gear/cap.glb", "jar", "jar_2"] as Array[String]
	assert_eq(CheckAsset.select(assets, options).files,
			{"res://assets/gear/cap.glb": "gear", "res://assets/generated/b_01/jar_2.glb": "generated"})
	options.only = ["rack"] as Array[String]
	assert_eq(CheckAsset.select(assets, options).files, {"res://assets/farm/rack.scn": "farm_thing"})
	options = {"only": [] as Array[String], "worn": true}
	assert_eq(CheckAsset.select(assets, options).files.values(), ["gear", "hair"])
	options.only = ["nope", "hair_strands"] as Array[String]
	var errors: Array = CheckAsset.select(assets, options).errors
	assert_eq(errors.size(), 2)
	assert_string_contains(errors[0], "no asset \"nope\"")
	assert_string_contains(errors[1], "hair_strands has no check")


func _run(args: Array) -> Array:
	var argv := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", TOOL, "--"])
	for arg: String in args:
		argv.append(arg)
	var output := []
	return [OS.execute(OS.get_executable_path(), argv, output, true), "".join(output)]


func test_its_exit_code_says_how_it_went() -> void:
	var result := _run(["--only", "boiler", "--only", ITEM])
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "PASSED: 0 of 2 assets have problems")
	result = _run(["--only", "no_such_asset"])
	assert_eq(result[0], 2, result[1])

	# A prop of its own that floats, listed in a manifest of its own.
	var path := SCRATCH + "assets/mossbrook_props/floating.glb"
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var floating := _box()
	floating.get_child(0).position.y += 1.0
	var state := GLTFState.new()
	var document := GLTFDocument.new()
	assert_eq(document.append_from_scene(floating, state), OK)
	assert_eq(document.write_to_filesystem(state, path), OK)
	var manifest: RefCounted = CheckAsset.AssetManifest.new()
	manifest.path = SCRATCH + "manifest.json"
	manifest.record([path], "res://tools/generate_props.gd")
	result = _run(["--manifest", manifest.path, "--only", "floating"])
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "PROBLEM: it does not stand on the ground")

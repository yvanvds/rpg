extends GutTest
## The procedural trees and bushes (docs/DESIGN.md, "Trees and foliage",
## #92): tools/generate_trees.gd builds each species in data/trees/ with
## Cosmo Tree Gen (addons/cosmo_tree_gen/) into assets/trees/<id>.scn, in
## our own materials: the bark in the prop shader, the leaf cards in the
## foliage shader (scenes/world/painterly_foliage.gdshader); and a
## species' bark brightness range (#201) is built into the tree.
##
## It runs under --headless: the generator needs no renderer. An asset test
## (#237): the foliage shader, and the leaves swaying in the wind as the
## world scatters trees, are in tests/test_painterly_foliage.gd; each placed
## tree's bark brightness in tests/test_tree_bark_brightness.gd.

const GenerateTrees := preload("res://tools/generate_trees.gd")
const GenerateTreeTextures := preload("res://tools/generate_tree_textures.gd")
const FOLIAGE_SHADER := preload("res://scenes/world/painterly_foliage.gdshader")
const PROP_SHADER := preload("res://scenes/world/painterly_prop.gdshader")
const MANIFEST := "res://tools/asset_manifest.json"
const OAK := "res://data/trees/oak.json"
const SCRATCH := "user://test_trees_species.json"


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))


func _species(data: Dictionary) -> Dictionary:
	var file := FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	return GenerateTrees.read_species(SCRATCH)


func _oak_data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(OAK))


# --- Data -----------------------------------------------------------------------


func test_every_species_file_reads_without_errors() -> void:
	var owned := GenerateTrees.species()
	assert_true(owned.has("oak"), "the sample tree")
	assert_true(owned.has("berry_bush"), "the sample low bush")
	for id: String in owned:
		var read := GenerateTrees.read_species(GenerateTrees.DATA_DIR + id + ".json")
		assert_eq(read.errors, [] as Array[String], "%s reads cleanly" % id)
		assert_true(read.species is CosmoTreePreset, "%s becomes a preset" % id)


func test_a_species_sets_the_generator_parameters_by_name() -> void:
	var preset: CosmoTreePreset = GenerateTrees.read_species(OAK).species
	var data := _oak_data()
	assert_eq(preset.trunk_params.height, float(data.trunk.height))
	assert_eq(preset.trunk_params.roots.count, int(data.trunk.roots.count), "the roots are a branch level")
	assert_eq(preset.branch_levels.size(), data.branch_levels.size())
	assert_eq(preset.branch_levels[0].count, int(data.branch_levels[0].count))
	assert_eq(preset.foliage_params.type, CosmoFoliageParams.Type.LEAVES)
	assert_eq(preset.foliage_params.leaf_count, int(data.foliage.leaf_count))
	assert_eq(preset.trunk_material.resource_path, data.bark_material)
	assert_eq(preset.foliage_material.resource_path, data.leaf_material)


func test_mistakes_in_a_species_file_are_reported() -> void:
	var data := _oak_data()
	data.erase("seed")
	data["colour"] = "green"
	data.trunk["heigth"] = 4.0
	data.branch_levels[0]["count"] = 2.5
	data.foliage["type"] = "needles"
	data.foliage["leaf_tip"] = "yes"
	# Missing and unknown keys are reported before the parameters are read.
	var messages := "\n".join(_species(data).errors)
	assert_string_contains(messages, "missing \"seed\"")
	assert_string_contains(messages, "unknown key \"colour\"")
	data["seed"] = 1
	data.erase("colour")
	messages = "\n".join(_species(data).errors)
	assert_string_contains(messages, "trunk: unknown parameter \"heigth\"")
	assert_string_contains(messages, "branch_levels[0].count")
	assert_string_contains(messages, "foliage.type: \"needles\"")
	assert_string_contains(messages, "foliage.leaf_tip")
	assert_null(_species(data).species, "no preset from a file with mistakes")


func test_a_material_without_an_albedo_texture_is_refused() -> void:
	var data := _oak_data()
	data["leaf_material"] = "res://assets/trees/missing.tres"
	assert_string_contains("\n".join(_species(data).errors), "leaf_material")


# --- The built tree --------------------------------------------------------------


func test_a_tree_builds_headless_with_three_lods_in_our_materials() -> void:
	var preset: CosmoTreePreset = GenerateTrees.read_species(OAK).species
	var tree := GenerateTrees.build(preset)
	var triangles := GenerateTrees.lod_triangles(tree)
	assert_eq(triangles.size(), 3)
	assert_gt(triangles[0], triangles[1], "LOD1 has fewer triangles than LOD0")
	assert_gt(triangles[1], triangles[2], "LOD2 has fewer triangles than LOD1")
	var lod0 := tree.get_node("CosmoTree_LOD0") as MeshInstance3D
	var lod2 := tree.get_node("CosmoTree_LOD2") as MeshInstance3D
	assert_eq(lod0.visibility_range_begin, 0.0)
	assert_gt(lod0.visibility_range_end, 0.0, "LOD0 hands over to LOD1")
	assert_eq(lod2.visibility_range_end, 0.0, "the last LOD stays in view")
	var mesh := lod0.mesh as ArrayMesh
	var bark := mesh.surface_get_material(mesh.surface_find_by_name("bark")) as ShaderMaterial
	var leaves := mesh.surface_get_material(mesh.surface_find_by_name("foliage")) as ShaderMaterial
	assert_eq(bark.shader, PROP_SHADER, "the bark is in the prop shader")
	assert_eq(leaves.shader, FOLIAGE_SHADER, "the leaves are in the foliage shader")
	assert_eq(bark.resource_path, preset.trunk_material.resource_path, "the material is linked, not copied")
	assert_not_null(tree.get_node_or_null("Collision"), "a trunk collider, with collision_max_height")
	tree.free()


func test_the_same_species_builds_the_same_tree() -> void:
	var preset: CosmoTreePreset = GenerateTrees.read_species(OAK).species
	var first := GenerateTrees.build(preset)
	var second := GenerateTrees.build(preset)
	var a := (first.get_node("CosmoTree_LOD0") as MeshInstance3D).mesh.surface_get_arrays(0)
	var b := (second.get_node("CosmoTree_LOD0") as MeshInstance3D).mesh.surface_get_arrays(0)
	assert_eq(a[Mesh.ARRAY_VERTEX], b[Mesh.ARRAY_VERTEX])
	first.free()
	second.free()


func _bark_arrays(tree: Node, lod: int) -> Array:
	var mesh := (tree.get_node("CosmoTree_LOD%d" % lod) as MeshInstance3D).mesh as ArrayMesh
	return mesh.surface_get_arrays(mesh.surface_find_by_name("bark"))


## Whether the bark of [param arrays] (a LOD0) meets round every tube: the
## same whole number of repeats at every height, each column of vertices
## straight up the texture. Counts the mistakes, so a failure is one line.
func _assert_bark_wraps(arrays: Array, what: String) -> void:
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var tubes := GenerateTrees.bark_tubes(arrays)
	assert_gt(tubes.size(), 1, "%s has a trunk and branches" % what)
	var covered := 0
	var open_rings := 0
	var slanted := 0
	for tube in tubes:
		var ring: int = tube.columns + 1
		var repeats := uvs[tube.first].x - uvs[tube.first + tube.columns].x
		for r: int in tube.rings:
			var start: int = tube.first + r * ring
			var round_it := uvs[start].x - uvs[start + tube.columns].x
			if round_it < 0.999 or absf(round_it - roundf(round_it)) > 0.001 or absf(round_it - repeats) > 0.001:
				open_rings += 1
			for j in ring:
				if absf(uvs[start + j].x - uvs[tube.first + j].x) > 0.001:
					slanted += 1
		covered += tube.rings * ring + 1 # and the cap's tip
	assert_eq(covered, uvs.size(), "%s: the tubes are all of the bark" % what)
	assert_eq(open_rings, 0, "%s: rings whose two ends don't match" % what)
	assert_eq(slanted, 0, "%s: vertices where the grain slants" % what)


func test_the_bark_meets_round_the_trunk_and_every_branch() -> void:
	var built := GenerateTrees.build(GenerateTrees.read_species(OAK).species)
	var committed := (load(GenerateTrees.species()["oak"][0]) as PackedScene).instantiate()
	for tree: Node in [built, committed]:
		var what := "the built oak" if tree == built else "the committed oak"
		var lod0 := _bark_arrays(tree, 0)
		_assert_bark_wraps(lod0, what)
		var uvs: PackedVector2Array = lod0[Mesh.ARRAY_TEX_UV]
		var trunk := GenerateTrees.bark_tubes(lod0)[0]
		assert_almost_eq(uvs[trunk.first].x - uvs[trunk.first + trunk.columns].x, 2.0, 0.001,
			"%s: the trunk, 1.9 m round above its flare, takes two repeats of a metre" % what)
		# The other LODs keep some of LOD0's vertices, with the same bark.
		var known := {}
		for i in lod0[Mesh.ARRAY_VERTEX].size():
			known[[lod0[Mesh.ARRAY_VERTEX][i], lod0[Mesh.ARRAY_TEX_UV][i]]] = true
		for lod in [1, 2]:
			var arrays := _bark_arrays(tree, lod)
			var strays := 0
			for i in arrays[Mesh.ARRAY_VERTEX].size():
				if not known.has([arrays[Mesh.ARRAY_VERTEX][i], arrays[Mesh.ARRAY_TEX_UV][i]]):
					strays += 1
			assert_eq(strays, 0, "%s: LOD%d's bark is mapped like LOD0's" % [what, lod])
	built.free()
	committed.free()


## Whether [param point] is inside the closed or nearly closed surface of
## [param triangles]: by the solid angle it fills, seen from there.
func _is_inside(point: Vector3, vertices: PackedVector3Array, triangles: PackedInt32Array) -> bool:
	var angle := 0.0
	for t in range(0, triangles.size(), 3):
		var a := vertices[triangles[t]] - point
		var b := vertices[triangles[t + 1]] - point
		var c := vertices[triangles[t + 2]] - point
		angle += 2.0 * atan2(a.dot(b.cross(c)), a.length() * b.length() * c.length()
			+ a.dot(b) * c.length() + b.dot(c) * a.length() + c.dot(a) * b.length())
	return absf(angle) > TAU


func test_every_branch_starts_inside_its_parent_and_runs_out_into_it() -> void:
	# The oak, and one that leaves its branches less room: thick and steep.
	var steep := _oak_data()
	steep.branch_levels[0].radius = 0.8
	steep.branch_levels[0].angle = 30.0
	steep.branch_levels[1].radius = 0.8
	var trees := {
		"the built oak": GenerateTrees.build(GenerateTrees.read_species(OAK).species),
		"the committed oak": (load(GenerateTrees.species()["oak"][0]) as PackedScene).instantiate(),
		"a steep, thick-branched oak": GenerateTrees.build(_species(steep).species),
	}
	for what: String in trees:
		var arrays := _bark_arrays(trees[what], 0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var tubes := GenerateTrees.bark_tubes(arrays)
		var triangles := GenerateTrees._tube_triangles(tubes, arrays[Mesh.ARRAY_INDEX])
		var roots := int(_oak_data().trunk.roots.count)
		var outside: Array[int] = []
		var blunt: Array[int] = []
		for t in range(1, tubes.size()):
			var tube := tubes[t]
			var parents := range(t)
			# A root's underside may show only below the ground.
			var ring: Array = Array(vertices.slice(tube.first, tube.first + tube.columns)).filter(
				func(v: Vector3) -> bool: return v.y > 0.0)
			if not parents.any(func(p: int) -> bool: return ring.all(
					func(v: Vector3) -> bool: return _is_inside(v, vertices, triangles[p]))):
				outside.append(t)
			if t >= tubes.size() - roots:
				continue
			# The generator's own first rings are square. Drawn down to a heel,
			# one is long and narrow.
			var sides: Array[float] = []
			for i in ring.size():
				for j in i:
					sides.append(ring[i].distance_to(ring[j]))
			if t <= int(_oak_data().branch_levels[0].count) and sides.max() < 1.7 * sides.min():
				blunt.append(t)
		assert_eq(outside, [] as Array[int], "%s: branches whose first ring shows" % what)
		assert_eq(blunt, [] as Array[int], "%s: trunk branches that end as a blunt beam" % what)
		trees[what].free()


func test_the_committed_trees_load_with_their_lods_and_linked_materials() -> void:
	for id: String in GenerateTrees.species():
		var path: String = GenerateTrees.species()[id][0]
		var tree := (load(path) as PackedScene).instantiate()
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GenerateTrees.DATA_DIR + id + ".json"))
		for lod in 3:
			assert_eq(tree.find_children("*_LOD%d" % lod, "MeshInstance3D", false, false).size(), 1,
				"%s has one LOD%d mesh" % [id, lod])
		var lod0 := tree.find_children("*_LOD0", "MeshInstance3D", false, false)[0] as MeshInstance3D
		var leaves := lod0.mesh.surface_get_material(lod0.mesh.surface_find_by_name("foliage"))
		assert_eq(leaves.resource_path, data.leaf_material, "%s links its leaf material" % id)
		assert_eq(tree.get_node_or_null("Collision") != null, data.has("collision_max_height"),
			"%s has a trunk collider only with collision_max_height" % id)
		tree.free()


func test_the_trees_and_their_textures_are_in_the_manifest() -> void:
	var assets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)).assets
	var tools := {
		"res://tools/generate_trees.gd": GenerateTrees.species(),
		"res://tools/generate_tree_textures.gd": GenerateTreeTextures.textures(),
	}
	for tool: String in tools:
		for id: String in tools[tool]:
			for file: String in tools[tool][id]:
				assert_true(assets.has(file), "%s is in the manifest" % file)
				assert_eq(assets.get(file, {}).get("tool"), tool, "%s is made by %s" % [file, tool])


func test_the_textures_import_with_mipmaps_and_the_leaves_keep_their_coverage() -> void:
	for id: String in GenerateTreeTextures.textures():
		var import := ConfigFile.new()
		var path: String = GenerateTreeTextures.textures()[id][0] + ".import"
		assert_eq(import.load(path), OK, "%s exists" % path)
		assert_true(import.get_value("params", "mipmaps/generate", false), "%s has mipmaps" % id)
		assert_eq(import.get_value("params", "mipmaps/preserve_alpha_test_coverage", false), id != "bark",
			"%s keeps its alpha-test coverage only if it is a cut-out" % id)


func test_the_oak_has_the_pipelines_textures_and_they_import_like_the_stand_ins() -> void:
	var data := _oak_data()
	for key: String in ["bark_material", "leaf_material"]:
		var texture: Texture2D = (load(data[key]) as ShaderMaterial).get_shader_parameter("albedo_texture")
		assert_string_starts_with(texture.resource_path, "res://assets/generated/trees_01/", "the oak's " + key)
		var import := ConfigFile.new()
		assert_eq(import.load(texture.resource_path + ".import"), OK)
		assert_true(import.get_value("params", "mipmaps/generate", false), "%s has mipmaps" % texture.resource_path)
		assert_eq(import.get_value("params", "mipmaps/preserve_alpha_test_coverage", false), key == "leaf_material",
			"%s keeps its alpha-test coverage only if it is a cut-out" % texture.resource_path)
		if key == "leaf_material":
			var leaves := texture.get_image()
			assert_lt(leaves.get_pixel(0, 0).a, 0.1, "the background is cut out")
			assert_gt(leaves.get_pixel(leaves.get_width() / 2, leaves.get_height() - 4).a, 0.5,
				"the stem is at the centre of the bottom edge")


# --- The bark's brightness (#201) -----------------------------------------------------


func _oak_range() -> Vector2:
	var data := _oak_data()
	return Vector2(data.bark_brightness[0], data.bark_brightness[1])


func test_a_species_sets_the_range_and_mistakes_are_reported() -> void:
	assert_lt(_oak_range().x, _oak_range().y, "the oak's bark varies")
	var built := GenerateTrees.build(GenerateTrees.read_species(OAK).species)
	assert_eq(built.bark_brightness, _oak_range(), "the built oak has its file's range")
	built.free()
	var committed := (load(GenerateTrees.species()["oak"][0]) as PackedScene).instantiate() as ProceduralTree
	assert_eq(committed.bark_brightness, _oak_range(), "the committed oak is built with its file's range")
	committed.free()

	var data := _oak_data()
	for wrong: Variant in [0.5, [0.5], [1.0, 0.5], [0.0, 1.0], ["dark", "light"]]:
		data.bark_brightness = wrong
		assert_string_contains("\n".join(_species(data).errors), "bark_brightness", "%s is refused" % [wrong])
	data.erase("bark_brightness")
	var plain := _species(data)
	assert_eq(plain.errors, [] as Array[String], "the range is optional")
	var tree := GenerateTrees.build(plain.species)
	assert_eq(tree.bark_brightness, Vector2.ONE, "without it every tree is alike")
	tree.free()

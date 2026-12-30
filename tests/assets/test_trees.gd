extends GutTest
## The tool that builds the procedural trees and bushes,
## tools/generate_trees.gd (docs/design/trees-and-foliage.md, #92): it reads a
## species' data file, builds it with Cosmo Tree Gen (addons/cosmo_tree_gen/)
## in our own materials, the bark in the prop shader and the leaf cards in the
## foliage shader, wraps the bark, runs the branches into their parents, and
## gives the tree its species' bark brightness range (#201) and whether it takes
## a forest's leaf colours (#406).
##
## It builds a species of its own, tests/fixtures/trees/sample_tree.json, never
## the trees in assets/trees/: to check one of those by hand,
## tools/check_asset.gd (#269). It runs under --headless: the generator needs no
## renderer. The foliage shader, and the leaves swaying in the wind as the
## world scatters trees, are in tests/test_painterly_foliage.gd; each placed
## tree's bark brightness in tests/test_tree_bark_brightness.gd.

const GenerateTrees := preload("res://tools/generate_trees.gd")
const FOLIAGE_SHADER := preload("res://scenes/world/painterly_foliage.gdshader")
const PROP_SHADER := preload("res://scenes/world/painterly_prop.gdshader")
const SAMPLE := "res://tests/fixtures/trees/sample_tree.json"
const SCRATCH := "user://test_trees_species.json"


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))


func _species(data: Dictionary) -> Dictionary:
	var file := FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	return GenerateTrees.read_species(SCRATCH)


func _sample_data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SAMPLE))


# --- Data -----------------------------------------------------------------------


func test_a_species_sets_the_generator_parameters_by_name() -> void:
	var preset: CosmoTreePreset = GenerateTrees.read_species(SAMPLE).species
	var data := _sample_data()
	assert_eq(preset.trunk_params.height, float(data.trunk.height))
	assert_eq(preset.trunk_params.roots.count, int(data.trunk.roots.count), "the roots are a branch level")
	assert_eq(preset.branch_levels.size(), data.branch_levels.size())
	assert_eq(preset.branch_levels[0].count, int(data.branch_levels[0].count))
	assert_eq(preset.foliage_params.type, CosmoFoliageParams.Type.LEAVES)
	assert_eq(preset.foliage_params.leaf_count, int(data.foliage.leaf_count))
	assert_eq(preset.trunk_material.resource_path, data.bark_material)
	assert_eq(preset.foliage_material.resource_path, data.leaf_material)


func test_mistakes_in_a_species_file_are_reported() -> void:
	var data := _sample_data()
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
	var data := _sample_data()
	data["leaf_material"] = "res://assets/trees/missing.tres"
	assert_string_contains("\n".join(_species(data).errors), "leaf_material")


# --- The built tree --------------------------------------------------------------


func test_a_tree_builds_headless_with_three_lods_in_our_materials() -> void:
	var preset: CosmoTreePreset = GenerateTrees.read_species(SAMPLE).species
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
	var preset: CosmoTreePreset = GenerateTrees.read_species(SAMPLE).species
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
	var tree := GenerateTrees.build(GenerateTrees.read_species(SAMPLE).species)
	var lod0 := _bark_arrays(tree, 0)
	_assert_bark_wraps(lod0, "the tree")
	var uvs: PackedVector2Array = lod0[Mesh.ARRAY_TEX_UV]
	var trunk := GenerateTrees.bark_tubes(lod0)[0]
	assert_almost_eq(uvs[trunk.first].x - uvs[trunk.first + trunk.columns].x, 2.0, 0.001,
		"the trunk, 1.9 m round above its flare, takes two repeats of a metre")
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
		assert_eq(strays, 0, "LOD%d's bark is mapped like LOD0's" % lod)
	tree.free()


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
	# The sample, and one that leaves its branches less room: thick and steep.
	var steep := _sample_data()
	steep.branch_levels[0].radius = 0.8
	steep.branch_levels[0].angle = 30.0
	steep.branch_levels[1].radius = 0.8
	var trees := {
		"the tree": GenerateTrees.build(GenerateTrees.read_species(SAMPLE).species),
		"a steep, thick-branched tree": GenerateTrees.build(_species(steep).species),
	}
	for what: String in trees:
		var arrays := _bark_arrays(trees[what], 0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var tubes := GenerateTrees.bark_tubes(arrays)
		var triangles := GenerateTrees._tube_triangles(tubes, arrays[Mesh.ARRAY_INDEX])
		var roots := int(_sample_data().trunk.roots.count)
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
			if t <= int(_sample_data().branch_levels[0].count) and sides.max() < 1.7 * sides.min():
				blunt.append(t)
		assert_eq(outside, [] as Array[int], "%s: branches whose first ring shows" % what)
		assert_eq(blunt, [] as Array[int], "%s: trunk branches that end as a blunt beam" % what)
		trees[what].free()


# --- The bark's brightness (#201) -----------------------------------------------------


func _sample_range() -> Vector2:
	var data := _sample_data()
	return Vector2(data.bark_brightness[0], data.bark_brightness[1])


func test_a_species_sets_the_range_and_mistakes_are_reported() -> void:
	assert_lt(_sample_range().x, _sample_range().y, "its bark varies")
	var built := GenerateTrees.build(GenerateTrees.read_species(SAMPLE).species)
	assert_eq(built.bark_brightness, _sample_range(), "the built tree has its file's range")
	built.free()

	var data := _sample_data()
	for wrong: Variant in [0.5, [0.5], [1.0, 0.5], [0.0, 1.0], ["dark", "light"]]:
		data.bark_brightness = wrong
		assert_string_contains("\n".join(_species(data).errors), "bark_brightness", "%s is refused" % [wrong])
	data.erase("bark_brightness")
	var plain := _species(data)
	assert_eq(plain.errors, [] as Array[String], "the range is optional")
	var tree := GenerateTrees.build(plain.species)
	assert_eq(tree.bark_brightness, Vector2.ONE, "without it every tree is alike")
	tree.free()


# --- The leaves' colour (#406) --------------------------------------------------------


func test_a_species_takes_a_leaf_palette_only_when_its_file_says_so() -> void:
	var data := _sample_data()
	var plain := GenerateTrees.build(_species(data).species)
	assert_false(plain.takes_leaf_palette, "not by itself")
	plain.free()
	data.takes_leaf_palette = true
	var read := _species(data)
	assert_eq(read.errors, [] as Array[String])
	var tree := GenerateTrees.build(read.species)
	assert_true(tree.takes_leaf_palette)
	tree.free()


func test_a_leaf_material_that_is_wrong_about_its_textures_light_is_reported() -> void:
	const MATERIAL := "user://test_trees_leaves.tres"
	var leaves := (load(_sample_data().leaf_material) as ShaderMaterial).duplicate() as ShaderMaterial
	leaves.set_shader_parameter(&"leaf_light", GenerateTrees.leaf_light(leaves) * 1.5)
	ResourceSaver.save(leaves, MATERIAL)
	var data := _sample_data()
	data.leaf_material = MATERIAL
	assert_eq(_species(data).errors, [] as Array[String], "of no matter without a palette")
	data.takes_leaf_palette = true
	assert_string_contains("\n".join(_species(data).errors), "needs leaf_light")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MATERIAL))


func test_every_card_has_a_chance_of_its_own_in_all_lods() -> void:
	var tree := GenerateTrees.build(GenerateTrees.read_species(SAMPLE).species)
	var chance_of := {}
	for lod in GenerateTrees.LOD_COUNT:
		var mesh := (tree.get_node("CosmoTree_LOD%d" % lod) as MeshInstance3D).mesh as ArrayMesh
		var arrays := mesh.surface_get_arrays(mesh.surface_find_by_name("foliage"))
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var wrong := 0
		for first in range(0, vertices.size(), 4):
			var middle := ((vertices[first] + vertices[first + 2]) * 0.5).snappedf(0.01)
			for i in 4:
				wrong += int(not is_equal_approx(colors[first + i].g, colors[first].g))
			# Two cards can cross at one place.
			if lod == 0:
				chance_of[middle] = chance_of.get(middle, []) + [colors[first].g]
			elif chance_of.has(middle):
				wrong += int(not chance_of[middle].has(colors[first].g))
		assert_eq(wrong, 0, "LOD%d: one for the whole card, the same as in LOD0" % lod)
	var chances: Array = chance_of.values().map(func(cards: Array) -> float: return cards[-1])
	assert_lt(chances.min(), 0.05)
	assert_gt(chances.max(), 0.95)
	tree.free()


# --- The kinds of the Elderwood (#407) --------------------------------------------------


func _foliage(tree: Node, lod: int) -> Array:
	var mesh := (tree.get_node("CosmoTree_LOD%d" % lod) as MeshInstance3D).mesh as ArrayMesh
	return mesh.surface_get_arrays(mesh.surface_find_by_name("foliage"))


func test_a_curve_is_a_list_of_points() -> void:
	var data := _sample_data()
	data.branch_levels[0].length_curve = [[0.0, 1.0], [1.0, 0.5]]
	var read := _species(data)
	assert_eq(read.errors, [] as Array[String])
	assert_almost_eq((read.species as CosmoTreePreset).branch_levels[0].length_curve.sample(0.5), 0.75, 0.01)
	data.branch_levels[0].length_curve = [[0.0, 1.0], [1.0]]
	assert_string_contains("\n".join(_species(data).errors), "length_curve")


func test_leaves_that_lie_are_turned_flat_about_their_own_stem() -> void:
	var data := _sample_data()
	data.foliage.leaf_double = false
	var stands := GenerateTrees.build(_species(data).species)
	data.leaves_lie = 1.0
	var lies := GenerateTrees.build(_species(data).species)
	for lod in GenerateTrees.LOD_COUNT:
		var before: PackedVector3Array = _foliage(stands, lod)[Mesh.ARRAY_VERTEX]
		var after: PackedVector3Array = _foliage(lies, lod)[Mesh.ARRAY_VERTEX]
		var steep := 0
		var moved := 0
		for first in range(0, after.size(), 4):
			var up := after[first].direction_to(after[first + 3])
			var across := after[first].direction_to(after[first + 1])
			steep += int(absf(across.y) > 0.01 and absf(up.y) < 0.95)
			moved += int(not ((after[first] + after[first + 1]) * 0.5).is_equal_approx((before[first] + before[first + 1]) * 0.5))
		assert_eq(steep, 0, "LOD%d: no card leans to a side" % lod)
		assert_eq(moved, 0, "LOD%d: each stays on its branch" % lod)
	stands.free()
	lies.free()


func test_only_the_large_cards_of_a_further_lod_show_all_clumps() -> void:
	var tree := GenerateTrees.build(GenerateTrees.read_species(SAMPLE).species)
	for lod in [0, 2]:
		var blues := {}
		for color: Color in _foliage(tree, lod)[Mesh.ARRAY_COLOR]:
			blues[color.b] = true
		assert_eq(blues.keys(), [0.0 if lod == 0 else 1.0], "LOD%d" % lod)
	tree.free()


func test_a_thin_trunk_is_whole_in_every_lod() -> void:
	var data := _sample_data()
	data.trunk.radius_bottom = 0.05
	data.trunk.radius_top = 0.02
	data.trunk.quality = 2
	var tree := GenerateTrees.build(_species(data).species)
	var top := GenerateTrees._tube_axis(GenerateTrees.bark_tubes(_bark_arrays(tree, 0))[0], _bark_arrays(tree, 0)[Mesh.ARRAY_VERTEX])[-1]
	for lod in GenerateTrees.LOD_COUNT:
		var arrays := _bark_arrays(tree, lod)
		var trunk := GenerateTrees.bark_tubes(arrays)[0]
		assert_gt(trunk.columns, 2, "LOD%d: it has a girth" % lod)
		assert_almost_eq(GenerateTrees._tube_axis(trunk, arrays[Mesh.ARRAY_VERTEX])[-1], top, Vector3.ONE * 0.02,
			"LOD%d: it goes on to its top" % lod)
	tree.free()


## A windharp is no work of the generator: a flat fan with holes in it (#457, tools/windharp_shape.gd).
func test_a_fan_is_flat_and_full_of_holes_and_solid_as_it_is_drawn() -> void:
	var data := _sample_data()
	data.erase("collision_max_height")
	data.merge({"trunk": {}, "branch_levels": [], "foliage": {"type": "none"}}, true)
	data["fan"] = {"trunks": [[0.0, 0.0, 1.5, 0.3]], "boughs": 5, "spread": 140.0, "long": [2.4, 3.0], "wide": 0.3, "thick": 0.24, "lean": 0.8, "cup": 0.5}
	var tree := GenerateTrees.build(_species(data).species)
	var triangles := GenerateTrees.lod_triangles(tree)
	assert_gt(triangles[0], triangles[1])
	assert_gt(triangles[1], triangles[2])
	var mesh := TreeField.meshes_of(tree)[0] as ArrayMesh
	var box := mesh.get_aabb()
	assert_gt(box.size.x, 1.6 * box.size.z, "it is spread to both sides, and flat along the wind")
	assert_lt(box.position.y, -0.3, "it stands in the ground")
	# Its top stands downwind.
	var top := Vector3.ZERO
	for place: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		top = place if place.y > top.y else top
	assert_gt(top.z, 0.3, "it leans away from the wind")
	# Rays along the wind go through it in places that have wood on both sides.
	var wood := mesh.generate_triangle_mesh()
	var holes := 0
	for up in range(18, 36):
		var row := ""
		for aside in range(-30, 31):
			row += " " if wood.intersect_ray(Vector3(aside * 0.08, up * 0.1, -6.0), Vector3.BACK).is_empty() else "#"
		holes += row.strip_edges().count("# ") if row.strip_edges() != "" else 0
	assert_gt(holes, 30, "one sees the sky through it")
	# From its front as from its back one sees the outer side of the wood.
	for way: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
		assert_gt(wood.intersect_ray(Vector3(0.0, 1.0, 0.0) - 6.0 * way, way).normal.dot(-way), 0.5)
	var faces := (tree.find_children("*", "CollisionShape3D", true, false)[0].shape as ConcavePolygonShape3D).get_faces()
	assert_gt(faces.size(), 300, "and it is solid")
	tree.free()
	var again := GenerateTrees.build(_species(data).species)
	assert_true(TreeField.meshes_of(again)[0].surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], "the same species is the same tree")
	again.free()


func test_a_fan_without_all_it_needs_is_reported() -> void:
	for wrong: Array in [["trunks", [[0.0, 1.0]], "fan.trunks"], ["long", 3.0, "fan.long"], ["lean", null, "\"lean\""], ["colour", 1.0, "unknown \"colour\""]]:
		var data := _sample_data()
		data["fan"] = {"trunks": [[0.0, 0.0, 1.5, 0.3]], "boughs": 5, "spread": 140.0, "long": [2.4, 3.0], "wide": 0.3, "thick": 0.24, "lean": 0.8, "cup": 0.5}
		data.fan[wrong[0]] = wrong[1]
		assert_string_contains("\n".join(_species(data).errors), wrong[2])


func test_a_dead_tree_ends_in_splinters() -> void:
	var data := _sample_data()
	data.foliage = {"type": "none"}
	data.trunk.radius_top = 0.1
	for level: Dictionary in data.branch_levels:
		level.terminal = false  # Or the trunk goes on in one of them, to a point.
	var ends: Array[float] = []
	for far: float in [0.0, 4.0]:
		data["snapped"] = far
		var tree := GenerateTrees.build(_species(data).species)
		var arrays := _bark_arrays(tree, 0)
		var trunk := GenerateTrees.bark_tubes(arrays)[0]
		var heights := PackedFloat32Array()
		for column: int in trunk.columns:
			heights.append(arrays[Mesh.ARRAY_VERTEX][trunk.first + (trunk.rings - 1) * (trunk.columns + 1) + column].y)
		var sorted := Array(heights)
		sorted.sort()
		ends.append(sorted[-1] - sorted[0])
		tree.free()
	assert_gt(ends[1], ends[0] + 0.15, "its end is jagged, and not when it is whole")


## Its trunk goes from side to side in soft curves, and what grows on it goes with it (#439).
func test_a_trunk_can_wind_with_its_branches_its_leaves_and_what_is_solid_of_it() -> void:
	var data := _sample_data()
	var straight := GenerateTrees.build(_species(data).species)
	data["winds"] = {"by": 0.4, "each": 6.0}
	var species: CosmoTreePreset = _species(data).species
	var wound := GenerateTrees.build(species)
	for lod in GenerateTrees.LOD_COUNT:
		var before: PackedVector3Array = _foliage(straight, lod)[Mesh.ARRAY_VERTEX]
		var after: PackedVector3Array = _foliage(wound, lod)[Mesh.ARRAY_VERTEX]
		assert_eq(after.size(), before.size())
		var farthest := 0.0
		for i in after.size():
			assert_almost_eq(after[i].y, before[i].y, 0.0001)
			farthest = maxf(farthest, after[i].distance_to(before[i]))
			if absf(after[i].y - before[i].y) > 0.0001:
				break
		assert_gt(farthest, 0.15, "its leaves go to the side, in LOD %d" % lod)
	var was := GenerateTrees.bark_tubes(_bark_arrays(straight, 0))
	var bark := _bark_arrays(wound, 0)
	var tubes := GenerateTrees.bark_tubes(bark)
	assert_eq(tubes.size(), was.size(), "all its branches are there")
	assert_gt(tubes[0].rings, 2 * was[0].rings, "with rings enough for a curve")
	var axis := GenerateTrees._tube_axis(tubes[0], bark[Mesh.ARRAY_VERTEX])
	var sharpest := 0.0
	for i in range(1, axis.size() - 2):
		sharpest = maxf(sharpest, axis[i - 1].direction_to(axis[i]).angle_to(axis[i].direction_to(axis[i + 1])))
	assert_lt(rad_to_deg(sharpest), 40.0, "and without corners")
	var foot := GenerateTrees._wound(PackedVector3Array([Vector3(0.2, 0, 0.1), Vector3(0.2, -0.3, 0.1)]), species)
	assert_eq(foot[0], Vector3(0.2, 0, 0.1), "it stands where it stood")
	assert_eq(foot[1], Vector3(0.2, -0.3, 0.1))
	# What is solid of it is where its bark is.
	var middle := axis.size() / 3
	var solid := Vector3.ZERO
	var count := 0
	for shape: CollisionShape3D in wound.find_children("*", "CollisionShape3D", true, false):
		for place in (shape.shape as ConcavePolygonShape3D).get_faces():
			if absf(place.y - axis[middle].y) < 0.25 and Vector2(place.x - axis[middle].x, place.z - axis[middle].z).length() < 0.6:
				solid += place
				count += 1
	if count > 0:
		assert_lt(Vector2(solid.x / count - axis[middle].x, solid.z / count - axis[middle].z).length(), 0.25)
	straight.free()
	wound.free()


## The parasol tree (#414): its crown is in flat layers with air between them, on the same tree.
func test_a_crown_can_be_in_storeys() -> void:
	const FROM := 2.0
	const EACH := 1.2
	var data := _sample_data()
	var before := GenerateTrees.build(_species(data).species)
	data["storeys"] = {"from": FROM, "each": EACH, "flat": 0.8}
	var after := GenerateTrees.build(_species(data).species)
	# How far the leaf cards are from the nearest storey, together.
	var off_storeys := func(tree: Node3D, lod: int) -> float:
		var places: PackedVector3Array = _foliage(tree, lod)[Mesh.ARRAY_VERTEX]
		var off := 0.0
		for card in range(0, places.size(), 4):
			var up := ((places[card].y + places[card + 2].y) / 2.0 - FROM) / EACH
			off += absf(up - roundf(up)) if up > 0.0 else 0.0
		return off
	for lod in GenerateTrees.LOD_COUNT:
		assert_eq(_foliage(after, lod)[Mesh.ARRAY_VERTEX].size(), _foliage(before, lod)[Mesh.ARRAY_VERTEX].size(), "it has the same leaves")
		assert_lt(off_storeys.call(after, lod), 0.45 * off_storeys.call(before, lod), "but in layers, in LOD %d" % lod)
	assert_eq(GenerateTrees.bark_tubes(_bark_arrays(after, 0)).size(), GenerateTrees.bark_tubes(_bark_arrays(before, 0)).size(), "and the same branches")
	var up := PackedVector3Array(range(60).map(func(i: int) -> Vector3: return Vector3(0.0, 0.1 * i, 0.0)))
	var moved := GenerateTrees._in_storeys(up, data.storeys)
	for i in range(1, up.size()):
		assert_gte(moved[i].y, moved[i - 1].y, "nothing passes what was above it")
	assert_eq(moved[0], up[0], "below the lowest it stays as it is")
	before.free()
	after.free()
	data["storeys"] = {"from": FROM}
	assert_string_contains("\n".join(_species(data).errors), "storeys: it needs a \"each\"")


func test_a_crown_can_die_back_from_its_top() -> void:
	var data := _sample_data()
	var whole := GenerateTrees.build(_species(data).species)
	var high := (_foliage(whole, 0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	data["bare_above"] = 3.0
	var bare := GenerateTrees.build(_species(data).species)
	for lod in GenerateTrees.LOD_COUNT:
		var arrays := _foliage(bare, lod)
		var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		assert_gt(corners.size(), 0, "it has leaves still")
		assert_lt(corners.size() / 6, places.size() / 4, "but fewer")
		var highest := 0.0
		for i in range(0, corners.size(), 6):
			var card := corners[i] / 4 * 4
			highest = maxf(highest, (places[card].y + places[card + 2].y) / 2.0)
		assert_lt(highest, 3.0 + GenerateTrees.RAGGED, "and none at its top, in LOD %d" % lod)
	assert_eq((_foliage(bare, 0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), high)
	assert_eq((_bark_arrays(bare, 0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), (_bark_arrays(whole, 0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "its branches go on")
	whole.free()
	bare.free()
	data["bare_above"] = "high"
	data["winds"] = {"by": 0.5}
	var messages := "\n".join(_species(data).errors)
	assert_string_contains(messages, "bare_above")
	assert_string_contains(messages, "winds: it needs a \"each\"")


func _hollow_sample() -> Dictionary:
	var data := _sample_data()
	data.trunk.erase("roots")
	data.trunk.merge({"radius_bottom": 1.1, "radius_top": 0.6, "height": 6.0, "quality": 2, "lean": 0.0, "wobble": 0.0}, true)
	data.hollow = {"height": 2.2, "width": 1.0, "wall": 0.2, "facing": 90.0, "material": data.bark_material}
	return data


func test_a_hollow_trunk_is_open_on_the_side_that_it_faces() -> void:
	var tree := GenerateTrees.build(_species(_hollow_sample()).species)
	var faces := (tree.get_node("Collision").find_children("*", "CollisionShape3D", true, false)[0] if not tree.get_node("Collision") is CollisionShape3D \
		else tree.get_node("Collision")).shape.get_faces() as PackedVector3Array
	var blocked := func(way: Vector3) -> bool:
		for t in range(0, faces.size(), 3):
			if Geometry3D.segment_intersects_triangle(Vector3.UP, Vector3.UP + way * 5.0, faces[t], faces[t + 1], faces[t + 2]) != null:
				return true
		return false
	assert_false(blocked.call(Vector3.RIGHT), "from inside, straight out through the opening")
	for way: Vector3 in [Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		assert_true(blocked.call(way), "the wood is closed towards %s" % way)
	for lod in GenerateTrees.LOD_COUNT:
		var mesh := (tree.get_node("CosmoTree_LOD%d" % lod) as MeshInstance3D).mesh as ArrayMesh
		assert_ne(mesh.surface_find_by_name("hollow"), -1, "LOD%d has the inside" % lod)
	tree.free()


## What is solid of a tree, and the ways that it blocks who stands in the middle at [param from]. (#426)
func _is_blocked(tree: Node3D, from: Vector3, way: Vector3) -> bool:
	for shape: CollisionShape3D in tree.find_children("*", "CollisionShape3D", true, false):
		var faces := (shape.shape as ConcavePolygonShape3D).get_faces()
		for t in range(0, faces.size(), 3):
			if Geometry3D.segment_intersects_triangle(from, from + way * 9.0, faces[t], faces[t + 1], faces[t + 2]) != null:
				return true
	return false


## Whether there is something over who stands in its middle, of what one sees from near by.
func _has_roof(tree: Node3D) -> bool:
	var mesh: ArrayMesh = TreeField.meshes_of(tree)[0]
	var faces := mesh.get_faces()
	for t in range(0, faces.size(), 3):
		if Geometry3D.segment_intersects_triangle(Vector3.UP, Vector3.UP * 30.0, faces[t], faces[t + 1], faces[t + 2]) != null:
			return true
	return false


func test_a_trunk_can_be_open_on_two_sides() -> void:
	var data := _hollow_sample()
	data.hollow.merge({"height": 3.0, "through": {"height": 2.6, "width": 0.9, "turn": 170.0}}, true)
	var tree := GenerateTrees.build(_species(data).species)
	var second := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(170.0))
	for up: float in [0.3, 1.0, 1.7]:
		assert_false(_is_blocked(tree, Vector3.UP * up, Vector3.RIGHT), "%.1f m up, in front" % up)
		assert_false(_is_blocked(tree, Vector3.UP * up, second), "%.1f m up, behind" % up)
		for way: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
			assert_true(_is_blocked(tree, Vector3.UP * up, way), "the wood is closed towards %s" % way)
	assert_true(_has_roof(tree))
	tree.free()


func test_a_trunk_that_broke_is_open_to_the_sky() -> void:
	var data := _hollow_sample()
	data.hollow["broken"] = 0.7
	data.branch_levels = [{"count": 6, "start": 0.45, "end": 0.7, "angle": 60.0, "length": 0.3, "radius": 0.2, "segments": 4}]
	data.foliage = {"type": "none"}
	var tree := GenerateTrees.build(_species(data).species)
	assert_false(_has_roof(tree))
	assert_true(_is_blocked(tree, Vector3.UP, Vector3.LEFT))
	for lod in GenerateTrees.LOD_COUNT:
		var bark := _bark_arrays(tree, lod)
		var nearest := INF
		var ends := Vector2(INF, -INF)
		for at: Vector3 in bark[Mesh.ARRAY_VERTEX]:
			if at.y > 0.0:
				nearest = minf(nearest, Vector2(at.x, at.z).length())
			if at.y > 4.0:
				ends = Vector2(minf(ends.x, at.y), maxf(ends.y, at.y))
		assert_gt(nearest, 0.3, "LOD%d: no stub reaches into its middle" % lod)
		assert_gt(ends.y, 4.5, "LOD%d: some of it still stands" % lod)
	tree.free()


## One walks into it upright: what is solid leaves a door, also where the arch is narrow at the height of a head.
func test_the_solid_trunk_leaves_a_door() -> void:
	var data := _hollow_sample()
	data.hollow.merge({"height": 2.8, "arch": 1.4}, true)
	var tree := GenerateTrees.build(_species(data).species)
	for aside: float in [-0.35, 0.0, 0.35]:
		assert_false(_is_blocked(tree, Vector3(0, 1.8, aside), Vector3.RIGHT), "%.1f m aside" % aside)
	tree.free()
	data.hollow.height = 1.0
	tree = GenerateTrees.build(_species(data).species)
	assert_true(_is_blocked(tree, Vector3.UP * 1.3, Vector3.RIGHT), "but not a low one")
	tree.free()


func test_a_hollow_without_all_it_needs_is_reported() -> void:
	var data := _hollow_sample()
	data.hollow.erase("wall")
	assert_string_contains("\n".join(_species(data).errors), "hollow: it needs a \"wall\"")
	data = _hollow_sample()
	data.hollow.material = "res://assets/trees/missing.tres"
	assert_string_contains("\n".join(_species(data).errors), "hollow.material")
	data = _hollow_sample()
	data.hollow["through"] = {"height": 2.0}
	data.hollow["roof"] = 1.0
	assert_string_contains("\n".join(_species(data).errors), "hollow.through: it needs a \"height\", a \"width\" and a \"turn\"")
	assert_string_contains("\n".join(_species(data).errors), "hollow: unknown \"roof\"")


## Ivy (#409): the species of the sample with ivy, which has all else from it.
func test_ivy_climbs_the_trunk_of_a_tree_that_is_otherwise_the_same() -> void:
	var folder := "user://test_trees_like"
	DirAccess.make_dir_recursive_absolute(folder)
	FileAccess.open(folder.path_join("sample.json"), FileAccess.WRITE).store_string(FileAccess.get_file_as_string(SAMPLE))
	FileAccess.open(folder.path_join("ivied.json"), FileAccess.WRITE).store_string(JSON.stringify({"like": "sample",
			"ivy": {"material": _sample_data().leaf_material, "height": 2.5, "strands": 4.0, "size": 0.4}}))
	var found := GenerateTrees.read_species(folder.path_join("ivied.json"))
	assert_eq(found.errors, [] as Array[String])
	if found.species == null:
		return
	var plain := GenerateTrees.build(GenerateTrees.read_species(SAMPLE).species)
	var ivied := GenerateTrees.build(found.species)
	var cards := []
	for lod in 3:
		var mesh := (ivied.get_node("CosmoTree_LOD%d" % lod) as MeshInstance3D).mesh as ArrayMesh
		var same := (plain.get_node("CosmoTree_LOD%d" % lod) as MeshInstance3D).mesh as ArrayMesh
		assert_eq(mesh.get_surface_count(), same.get_surface_count() + 1)
		for surface in same.get_surface_count():
			assert_eq(mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX], same.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX], "the tree is the same")
		var places: PackedVector3Array = mesh.surface_get_arrays(mesh.surface_find_by_name("ivy"))[Mesh.ARRAY_VERTEX]
		cards.append(places.size() / 4)
		if lod == 0:
			var axis := GenerateTrees._tube_axis(GenerateTrees.bark_tubes(_bark_arrays(ivied, 0))[0], _bark_arrays(ivied, 0)[Mesh.ARRAY_VERTEX])
			for i in range(0, places.size(), 4):
				var foot := (places[i] + places[i + 1]) / 2.0
				var away := INF
				for ring in axis.size() - 1:
					away = minf(away, foot.distance_to(Geometry3D.get_closest_point_to_segment(foot, axis[ring], axis[ring + 1])))
				if away > 0.8 or foot.y > 2.6:
					fail_test("a clump that does not hold on to the trunk: %s" % foot)
					break
	assert_true(cards[0] > cards[1] and cards[1] > cards[2] and cards[2] > 0, "%s" % [cards])
	plain.free()
	ivied.free()
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	var data := _sample_data()
	data["like"] = "no_such_tree"
	assert_string_contains("\n".join(_species(data).errors), "there is no species no_such_tree")
	data.erase("like")
	data["ivy"] = {"height": 2.0}
	assert_string_contains("\n".join(_species(data).errors), "ivy: it needs a")


func test_bark_with_a_normal_map_gets_tangents() -> void:
	const MATERIAL := "user://test_trees_bark.tres"
	var data := _sample_data()
	var bark := (load(data.bark_material) as ShaderMaterial).duplicate() as ShaderMaterial
	bark.set_shader_parameter(&"normal_texture", bark.get_shader_parameter(&"albedo_texture"))
	ResourceSaver.save(bark, MATERIAL)
	data.bark_material = MATERIAL
	var tree := GenerateTrees.build(_species(data).species)
	for lod in GenerateTrees.LOD_COUNT:
		var arrays := _bark_arrays(tree, lod)
		var first := GenerateTrees.bark_tubes(arrays)[0].columns as int + 1  # The trunk's second ring.
		var place: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var tangent := Vector3(arrays[Mesh.ARRAY_TANGENT][first * 4 + 4], arrays[Mesh.ARRAY_TANGENT][first * 4 + 5],
			arrays[Mesh.ARRAY_TANGENT][first * 4 + 6])
		assert_lt(tangent.dot(place[first].direction_to(place[first + 2])), -0.7, "LOD%d: round the trunk, as the texture runs" % lod)
	tree.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MATERIAL))


## The Gloamwood's giants, moss and ferns (#412).
func _giant_sample() -> Dictionary:
	var data := _sample_data()
	data.trunk.erase("roots")
	data.trunk.merge({"radius_bottom": 1.0, "radius_top": 0.6, "height": 6.0, "quality": 2, "lean": 0.0, "wobble": 0.0}, true)
	data.buttresses = {"count": 6.0, "reach": 4.0, "height": 2.4, "thick": 0.4, "depth": 1.0, "forks": 0.0}
	return data


func test_buttresses_are_solid_walls_with_room_between_them() -> void:
	var tree := GenerateTrees.build(_species(_giant_sample()).species)
	for lod in GenerateTrees.LOD_COUNT:
		var wide := 0.0
		for place: Vector3 in _bark_arrays(tree, lod)[Mesh.ARRAY_VERTEX]:
			assert_true(place.is_finite())
			if place.y > 0.0 and place.y < 0.5:
				wide = maxf(wide, Vector2(place.x, place.z).length())
		assert_gt(wide, 2.8, "LOD%d has them" % lod)
	var faces := (tree.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D).shape.get_faces() as PackedVector3Array
	# In a ring round the trunk: where a wall is, and where it is free.
	var changes := 0
	for step in 361:
		var from := Vector3(2.2, 0.6, 0).rotated(Vector3.UP, TAU * step / 360.0)
		var to := Vector3(2.2, 0.6, 0).rotated(Vector3.UP, TAU * (step + 1) / 360.0)
		for t in range(0, faces.size(), 3):
			if Geometry3D.segment_intersects_triangle(from, to, faces[t], faces[t + 1], faces[t + 2]) != null:
				changes += 1
				break
	assert_between(changes, 8, 14, "into most of the six, and out again")
	tree.free()


func test_moss_hangs_from_the_branches_and_stays_clear_of_the_ground() -> void:
	var data := _sample_data()
	data.hangs = [{"material": data.leaf_material, "count": 40.0, "size": 1.0, "wide": 0.5, "from": 1.0, "to": 20.0, "clear": 1.2}]
	var tree := GenerateTrees.build(_species(data).species)
	var cards := []
	for lod in GenerateTrees.LOD_COUNT:
		var mesh := (tree.get_node("CosmoTree_LOD%d" % lod) as MeshInstance3D).mesh as ArrayMesh
		var places: PackedVector3Array = mesh.surface_get_arrays(mesh.surface_find_by_name("hang_0"))[Mesh.ARRAY_VERTEX]
		cards.append(places.size() / 4)
		for i in range(0, places.size(), 4):
			if places[i].y <= places[i + 2].y or places[i + 2].y < 1.15:
				fail_test("it hangs down, and not lower than it may: %s to %s" % [places[i], places[i + 2]])
				break
	assert_true(cards[0] > cards[1] and cards[1] > cards[2] and cards[2] > 0, "%s" % [cards])
	tree.free()


func test_the_fronds_of_a_fern_arch_over() -> void:
	var data := _sample_data()
	data.foliage = {"type": "none"}
	data.fronds = {"count": 10.0, "long": 3.0, "wide": 0.4, "rise": 55.0, "droop": 150.0}
	var tree := GenerateTrees.build(_species(data).species)
	for lod in GenerateTrees.LOD_COUNT:
		var places: PackedVector3Array = _foliage(tree, lod)[Mesh.ARRAY_VERTEX]
		var pieces: int = GenerateTrees.FROND_PIECES[lod]
		var row := 3 * (pieces + 1)
		assert_eq(places.size() % row, 0)
		# Those outside: the young ones in the middle stand up.
		for i in range(0, places.size() / row / 2 * row, row):
			var root := places[i + 1]
			var end := places[i + row - 2]
			var highest := root.y
			for k in range(i + 1, i + row, 3):
				highest = maxf(highest, places[k].y)
			if highest < root.y + 0.4 or end.y > highest - 0.05:
				fail_test("LOD%d: a frond that does not rise and hang over: %s to %s, at most %.2f" % [lod, root, end, highest])
				break
	tree.free()


func test_what_is_missing_of_buttresses_moss_and_fronds_is_reported() -> void:
	var data := _giant_sample()
	data.buttresses.erase("reach")
	data.fronds = {"count": 3.0}
	data.hangs = [{"material": data.leaf_material, "count": 4.0}]
	var errors := "\n".join(_species(data).errors)
	for wrong: String in ["buttresses: it needs a \"reach\"", "fronds: it needs a \"long\"", "hangs[0]: it needs a \"size\""]:
		assert_string_contains(errors, wrong)


# --- What only the magical trees have (#455) --------------------------------------


## The sample, without roots of its own, high on three legs.
func _raised_sample() -> Dictionary:
	var data := _sample_data()
	data["_comment"] = "The sample, high on its roots."
	data.trunk.erase("roots")
	data.trunk.sink_depth = 0.0
	data["solid_as_drawn"] = true
	data["legs"] = {"lift": 3.0, "depth": 1.2, "under": 0.3, "rises": 0.6, "each": []}
	for turn: float in [0.0, 120.0, 240.0]:
		data.legs.each.append({"turn": turn, "reach": 3.0, "thick": 0.3, "knee": 0.6, "out": 0.6, "down": 1.0, "bend": 0.2, "toes": 3.0})
	return data


func test_a_tree_can_stand_high_on_its_roots() -> void:
	var read := _species(_raised_sample())
	assert_eq(read.get("errors", []).size(), 0, "%s" % [read.get("errors")])
	var tree: Node3D = GenerateTrees.build(read.species)
	autofree(tree)
	for lod in 3:
		var low := 0
		for place: Vector3 in _bark_arrays(tree, lod)[Mesh.ARRAY_VERTEX]:
			# Under it there is nothing up to where one can walk.
			assert_false(place.y > 0.1 and place.y < 2.2 and Vector2(place.x, place.z).length() < 1.2, "LOD%d has nothing under the trunk, but %s" % [lod, place])
			low += int(place.y < -1.0)
		assert_gt(low, 3, "LOD%d has feet that go deep into the ground" % lod)
	assert_false(_is_blocked(tree, Vector3(1.0, 2.2, 0), Vector3.LEFT), "one can stand there")
	assert_true(_is_blocked(tree, Vector3(0, 0.5, 0), Vector3.BACK), "a root is solid")
	assert_false(_is_blocked(tree, Vector3(0, 1.0, 0), Vector3.BACK.rotated(Vector3.UP, PI / 3.0)), "and between two there is a way")
	# Its trunk begins up there, and its crown went with it.
	var box := (tree.find_child("*_LOD0", true, false) as MeshInstance3D).mesh.get_aabb()
	assert_gt(box.end.y, 3.0 + 5.5)


func test_an_arch_can_shimmer_and_twigs_can_have_drops() -> void:
	var data := _raised_sample()
	data.legs.each.pop_back()
	data.legs.each[1].turn = 180.0
	data["shimmer"] = {"material": "res://assets/trees/gate_shimmer.tres"}
	data["drops"] = {"material": "res://assets/trees/dewdrops.tres", "count": 40.0, "size": 0.05}
	var tree: Node3D = GenerateTrees.build(_species(data).species)
	autofree(tree)
	var counts: Array[int] = []
	for lod in 3:
		var mesh := (tree.find_child("*_LOD%d" % lod, true, false) as MeshInstance3D).mesh as ArrayMesh
		var shimmer := mesh.surface_find_by_name("shimmer")
		assert_eq(shimmer != -1, lod < 2, "from far off one doesn't see it")
		if shimmer != -1:
			for place: Vector3 in mesh.surface_get_arrays(shimmer)[Mesh.ARRAY_VERTEX]:
				assert_true(place.y < 3.2 and absf(place.z) < 3.3 and absf(place.x) < 0.6, "%s is in the arch" % place)
		var arrays := mesh.surface_get_arrays(mesh.surface_find_by_name("drops"))
		counts.append(arrays[Mesh.ARRAY_VERTEX].size() / 4)
		for i in counts[-1]:
			assert_eq(arrays[Mesh.ARRAY_VERTEX][4 * i], arrays[Mesh.ARRAY_VERTEX][4 * i + 2], "its corners lie in one place")
			assert_gt(arrays[Mesh.ARRAY_VERTEX][4 * i].y, 3.0, "it hangs in the crown")
			assert_gt(arrays[Mesh.ARRAY_TEX_UV2][4 * i].x, 0.02)
	assert_eq(counts[0], 40)
	assert_true(counts[0] > counts[1] and counts[1] > counts[2], "fewer from farther off: %s" % [counts])


func test_what_is_missing_of_legs_shimmer_and_drops_is_reported() -> void:
	var data := _raised_sample()
	data.legs.erase("lift")
	assert_string_contains("\n".join(_species(data).errors), "legs:")
	data = _raised_sample()
	data.legs.each[0]["knees"] = 2.0
	assert_string_contains("\n".join(_species(data).errors), "legs.each")
	data = _raised_sample()
	data.legs.each.resize(1)
	assert_string_contains("\n".join(_species(data).errors), "takes two")
	data = _sample_data()
	data["shimmer"] = {"material": "res://assets/trees/gate_shimmer.tres"}
	data["drops"] = {"material": "res://assets/trees/dewdrops.tres", "count": 5.0}
	var errors := "\n".join(_species(data).errors)
	assert_string_contains(errors, "shimmer:")
	assert_string_contains(errors, "drops:")


# --- A trunk wound like a corkscrew, and a machine in a trunk (#456) ----------------


func test_a_trunk_can_be_wound_like_a_corkscrew() -> void:
	var data := _sample_data()
	data["_comment"] = "The sample, on a corkscrew."
	data.trunk.erase("roots")
	data.trunk.sink_depth = 0.0
	for way: float in [1.0, -1.0]:
		data["coil"] = {"lift": 6.0, "depth": 0.8, "thick": 0.3, "by": 0.45, "each": 2.0, "way": way, "cords": 3.0, "toes": 5.0}
		var read := _species(data)
		assert_eq(read.get("errors", []).size(), 0, "%s" % [read.get("errors")])
		var tree: Node3D = GenerateTrees.build(read.species)
		autofree(tree)
		for lod in 3:
			# The middle of what there is at some heights goes round, and all the way.
			var turned := 0.0
			var last := Vector2.ZERO
			for step in 13:
				var middle := Vector2.ZERO
				var count := 0
				for place: Vector3 in _bark_arrays(tree, lod)[Mesh.ARRAY_VERTEX]:
					if absf(place.y - 1.5 - 0.2 * step) < 0.2:
						middle += Vector2(place.x, place.z)
						count += 1
				middle /= maxi(count, 1)
				assert_gt(middle.length(), 0.15, "LOD%d, %.1f m up: beside its middle" % [lod, 1.5 + 0.2 * step])
				turned += last.angle_to(middle) if step > 0 else 0.0
				last = middle
			assert_between(turned * way, 0.8 * TAU, 1.7 * TAU, "LOD%d goes round, the way that it says" % lod)
		assert_true(range(-4, 5).any(func(aside: int) -> bool: return _is_blocked(tree, Vector3(2.0, 1.0, 0.15 * aside), Vector3.LEFT)), "it is solid")
	data["legs"] = _raised_sample().legs
	assert_string_contains("\n".join(_species(data).errors), "coil:")
	data.erase("legs")
	data.coil.erase("by")
	assert_string_contains("\n".join(_species(data).errors), "coil: it needs a \"by\"")


func test_a_lamp_tree_holds_a_knot_in_its_arms() -> void:
	var data := _sample_data()
	data["_comment"] = "The sample, with a lamp on it."
	var without: Node3D = GenerateTrees.build(_species(_sample_data()).species)
	autofree(without)
	data["lamp"] = {"material": "res://assets/trees/lamp_knot.tres", "size": 0.2, "arms": 6.0, "thick": 0.03, "wide": 0.4, "high": 0.8, "twist": 60.0, "gapes": 0.0, "broken": 0.0}
	var read := _species(data)
	assert_eq(read.get("errors", []).size(), 0, "%s" % [read.get("errors")])
	var tree: Node3D = GenerateTrees.build(read.species)
	autofree(tree)
	var before := Vector3.INF
	for lod in 3:
		var mesh := (tree.find_child("*_LOD%d" % lod, true, false) as MeshInstance3D).mesh as ArrayMesh
		var middle := LampGlow.knot_of(mesh)
		assert_true(middle.is_finite(), "LOD%d has a knot that gives light" % lod)
		assert_true(lod == 0 or middle.distance_to(before) < 0.05, "in the same place from any distance")
		before = middle
		for place: Vector3 in mesh.surface_get_arrays(mesh.surface_find_by_name("lamp"))[Mesh.ARRAY_VERTEX]:
			assert_between(place.distance_to(middle), 0.1, 0.32)
		var added := _bark_arrays(tree, lod)[Mesh.ARRAY_VERTEX].size() as int - _bark_arrays(without, lod)[Mesh.ARRAY_VERTEX].size() as int
		assert_gt(added, 60, "LOD%d has arms round it" % lod)
		var over := 0
		for place: Vector3 in _bark_arrays(tree, lod)[Mesh.ARRAY_VERTEX]:
			over += int(place.y > middle.y + 0.25 and Vector2(place.x - middle.x, place.z - middle.z).length() < 0.25)
		assert_gt(over, 5, "LOD%d: they close over it" % lod)
	assert_eq(LampGlow.knot_of((without.find_child("*_LOD0", true, false) as MeshInstance3D).mesh), Vector3.INF)
	data.lamp.erase("arms")
	data.lamp["oil"] = 1.0
	var errors := "\n".join(_species(data).errors)
	assert_string_contains(errors, "lamp")


func _sample_with_machine() -> Dictionary:
	var data := _sample_data()
	data["_comment"] = "The sample, with one of each part in it."
	data["machine"] = {"material": "res://assets/trees/old_metal.tres", "parts": [
		{"what": "wheel", "turn": 90.0, "up": 2.0, "out": 0.6, "size": 1.0, "teeth": 12.0, "spokes": 4.0, "thick": 0.15, "gone": 1.0},
		{"what": "shaft", "turn": 0.0, "up": 2.0, "out": 0.0, "size": 0.08, "long": 2.0},
		{"what": "pipe", "way": [[180.0, 1.0, 0.2], [180.0, 1.2, 1.0], [180.0, 2.0, 1.0]], "size": 0.08},
		{"what": "boiler", "turn": 270.0, "up": 0.6, "out": 2.0, "size": 0.5, "long": 1.2},
		{"what": "frame", "turn": 90.0, "up": 5.0, "out": 0.0, "wide": 3.0, "high": 1.0, "deep": 1.0, "thick": 0.15, "feet": 0.4},
	], "lips": [{"turn": 90.0, "up": 2.0, "wide": 0.4, "high": 1.4, "thick": 0.1, "runs": 1.0}]}
	return data


func test_a_tree_can_have_grown_round_a_machine() -> void:
	var without: Node3D = GenerateTrees.build(_species(_sample_data()).species)
	autofree(without)
	var read := _species(_sample_with_machine())
	assert_eq(read.get("errors", []).size(), 0, "%s" % [read.get("errors")])
	var tree: Node3D = GenerateTrees.build(read.species)
	autofree(tree)
	var triangles: Array[int] = []
	for lod in 3:
		var mesh := (tree.find_child("*_LOD%d" % lod, true, false) as MeshInstance3D).mesh as ArrayMesh
		var metal := mesh.surface_get_arrays(mesh.surface_find_by_name("metal"))
		var places: PackedVector3Array = metal[Mesh.ARRAY_VERTEX]
		triangles.append(metal[Mesh.ARRAY_INDEX].size() / 3)
		# The same outline in each, so that nothing jumps where one takes the place of another.
		var most := Vector2(-INF, -INF)
		for place in places:
			if place.y > 1.2 and place.y < 2.8:
				most.x = maxf(most.x, place.x)
			most.y = maxf(most.y, place.y)
		assert_almost_eq(most.x, 1.6, 0.25, "LOD%d: the wheel sticks out" % lod)
		assert_almost_eq(most.y, 5.6, 0.25, "LOD%d: and the frame is up there" % lod)
		# What looks out does so in the texture's own band.
		for uv: Vector2 in metal[Mesh.ARRAY_TEX_UV]:
			if uv.x < 0.0 or uv.x > 1.0:
				assert_between(uv.x, 0.0, 1.0)
		assert_gt(_bark_arrays(tree, lod)[Mesh.ARRAY_VERTEX].size(), _bark_arrays(without, lod)[Mesh.ARRAY_VERTEX].size(), "the bark has a lip more")
	assert_true(triangles[0] > triangles[1] and triangles[1] > triangles[2], "%s" % [triangles])
	assert_true(_is_blocked(tree, Vector3(-4.0, 0.6, 0), Vector3.RIGHT), "the boiler is solid")
	assert_false(_is_blocked(without, Vector3(-2.0, 0.6, 3.0), Vector3.FORWARD))
	assert_true(_is_blocked(tree, Vector3(-2.0, 0.6, 3.0), Vector3.FORWARD))
	# Verdigris runs down below the lip, and nowhere else.
	var arrays := _bark_arrays(tree, 0)
	var green := 0
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		if arrays[Mesh.ARRAY_COLOR][i].r > 0.5:
			var place: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
			green += 1
			assert_true(place.x > -0.3 and place.y < 3.1 and place.y > -0.6, "%s is below it" % place)
	assert_gt(green, 10)


func test_what_is_wrong_with_a_machine_is_reported() -> void:
	for wrong: Array in [["what", "sail", "each is one of"], ["teeth", "many", "a wheel needs a \"teeth\""], ["colour", 1.0, "a wheel has no \"colour\""]]:
		var data := _sample_with_machine()
		data.machine.parts[0][wrong[0]] = wrong[1]
		assert_string_contains("\n".join(_species(data).errors), wrong[2])
	var data := _sample_with_machine()
	data.machine.lips[0].erase("runs")
	assert_string_contains("\n".join(_species(data).errors), "machine.lips")
	data = _sample_with_machine()
	data.machine.material = "res://assets/trees/gold.tres"
	assert_string_contains("\n".join(_species(data).errors), "machine.material")

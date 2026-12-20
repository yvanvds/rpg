extends GutTest
## Each placed tree has its own bark brightness (#201; docs/DESIGN.md, "Trees
## and foliage"), within its species' range, from where it stands: a tree
## placed by itself (ProceduralTree sets the prop shader's instance uniform)
## and the copies Scatter draws (MultiMesh custom data).
##
## Without a renderer a MultiMesh keeps no custom data, so what each copy is
## drawn with, and the rendered bark, are checked only with a display
## (xvfb-run, not --headless).

const GenerateTrees := preload("res://tools/generate_trees.gd")
const PROP_SHADER := preload("res://scenes/world/painterly_prop.gdshader")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
const OAK := "res://data/trees/oak.json"
const GRASS := "res://assets/kenney_survival_kit/grass.glb"
const SCRATCH := "user://test_tree_bark_brightness.json"


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))


func _oak() -> PackedScene:
	return load(GenerateTrees.species()["oak"][0])


func _oak_range() -> Vector2:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OAK))
	return Vector2(data.bark_brightness[0], data.bark_brightness[1])


## The oak with [param brightness_range] instead of its own.
func _oak_with(brightness_range: Vector2) -> PackedScene:
	var tree := _oak().instantiate() as ProceduralTree
	tree.bark_brightness = brightness_range
	var scene := PackedScene.new()
	scene.pack(tree)
	tree.free()
	return scene


## The brightness set on each LOD of an oak placed at [param place].
func _placed_brightness(place: Vector3) -> Array[float]:
	var tree := _oak().instantiate() as Node3D
	tree.position = place
	add_child(tree)
	var values: Array[float] = []
	for lod in GenerateTrees.LOD_COUNT:
		var mesh := tree.get_node("CosmoTree_LOD%d" % lod) as MeshInstance3D
		values.append(float(mesh.get_instance_shader_parameter(&"brightness")))
	tree.free()
	return values


func _scatter(model: PackedScene, parent: Node = self, count := 12) -> Scatter:
	var terrain := Terrain.new()
	terrain.size = Vector2(80, 80)
	terrain.playable_area = Rect2(-40, -40, 80, 80)
	terrain.features_root = ^""
	var scatter := Scatter.new()
	scatter.models = [model]
	scatter.terrain = terrain
	scatter.area = Rect2(-30, -30, 60, 60) if count > 1 else Rect2(-1, -1, 2, 2)
	scatter.count = count
	scatter.min_distance = 6.0
	parent.add_child(terrain)
	parent.add_child(scatter)
	if parent == self:
		autofree(terrain)
		autofree(scatter)
	return scatter


func _instances(scatter: Scatter) -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	for node in scatter.find_children("*", "MultiMeshInstance3D", false, false):
		out.append(node)
	return out


# --- The species' range -----------------------------------------------------------


func test_a_place_gives_one_brightness_spread_over_the_range() -> void:
	var limits := Vector2(0.4, 1.2)
	var values: Array[float] = []
	for x in 20:
		for z in 20:
			values.append(ProceduralTree.brightness_at(Vector3(x * 4.0 - 40.0, 0.0, z * 4.0 - 40.0), limits))
	assert_between(values.min(), 0.4, 0.45, "some trees are near the darkest")
	assert_between(values.max(), 1.15, 1.2, "some trees are near the brightest")
	var mean: float = values.reduce(func(sum: float, v: float) -> float: return sum + v) / values.size()
	assert_almost_eq(mean, 0.8, 0.05, "spread evenly between them")
	var place := Vector3(12.34, 0.0, -56.78)
	assert_eq(ProceduralTree.brightness_at(place, limits), ProceduralTree.brightness_at(place + Vector3.UP * 3.0, limits),
		"putting a tree on the ground doesn't change it")
	assert_eq(ProceduralTree.brightness_at(place, Vector2.ONE), 1.0, "no range, no change")


func test_a_species_sets_the_range_and_mistakes_are_reported() -> void:
	assert_lt(_oak_range().x, _oak_range().y, "the oak's bark varies")
	var built := GenerateTrees.build(GenerateTrees.read_species(OAK).species)
	assert_eq(built.bark_brightness, _oak_range(), "the built oak has its file's range")
	built.free()
	var committed := _oak().instantiate() as ProceduralTree
	assert_eq(committed.bark_brightness, _oak_range(), "the committed oak is built with its file's range")
	committed.free()

	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OAK))
	for wrong: Variant in [0.5, [0.5], [1.0, 0.5], [0.0, 1.0], ["dark", "light"]]:
		data.bark_brightness = wrong
		assert_string_contains("\n".join(_read(data).errors), "bark_brightness", "%s is refused" % [wrong])
	data.erase("bark_brightness")
	var plain := _read(data)
	assert_eq(plain.errors, [] as Array[String], "the range is optional")
	var tree := GenerateTrees.build(plain.species)
	assert_eq(tree.bark_brightness, Vector2.ONE, "without it every tree is alike")
	tree.free()


func _read(data: Dictionary) -> Dictionary:
	var file := FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	return GenerateTrees.read_species(SCRATCH)


# --- A tree placed by itself ------------------------------------------------------


func test_two_placed_trees_differ_and_each_is_the_same_in_every_lod_and_after_a_reload() -> void:
	assert_true(RegEx.create_from_string("instance uniform float brightness\\b").search(PROP_SHADER.code) != null,
		"brightness is an instance uniform, so trees share one material")
	var limits := _oak_range()
	var here := _placed_brightness(Vector3(3.0, 0.0, 4.0))
	var there := _placed_brightness(Vector3(11.0, 0.0, -7.0))
	for values in [here, there]:
		assert_between(values[0], limits.x, limits.y, "within the species' range")
		assert_eq(values, [values[0], values[0], values[0]] as Array[float], "every LOD has the same value")
	assert_gt(absf(here[0] - there[0]), 0.01, "trees at different places differ")
	assert_eq(_placed_brightness(Vector3(3.0, 0.0, 4.0)), here, "the same tree after a reload")


# --- Scattered trees --------------------------------------------------------------


func test_scattered_trees_differ_and_keep_their_brightness() -> void:
	var limits := _oak_range()
	var scatter := _scatter(_oak())
	await wait_physics_frames(2)
	assert_eq(scatter.transforms.size(), 12, "all oaks placed")
	assert_eq(scatter.bark_brightness.size(), 12, "a brightness for each")
	var distinct := {}
	for i in scatter.transforms.size():
		var value := scatter.bark_brightness[i]
		assert_between(value, limits.x, limits.y, "within the species' range")
		assert_almost_eq(value, ProceduralTree.brightness_at(scatter.transforms[i].origin, limits), 0.0001,
			"the same as a tree placed there by itself")
		distinct[snappedf(value, 0.001)] = true
	assert_gt(distinct.size(), 8, "the trees differ")
	var before := scatter.bark_brightness.duplicate()
	scatter.build()
	assert_eq(scatter.bark_brightness, before, "the same trees after a rebuild")
	for node in _instances(scatter):
		assert_true(node.multimesh.use_custom_data, "every LOD's MultiMesh carries the brightness")

	if DisplayServer.get_name() == "headless":
		return
	# What each copy is drawn with, in every LOD.
	var wrong := 0
	var drawn := {}
	for node in _instances(scatter):
		for i in node.multimesh.instance_count:
			var place := node.multimesh.get_instance_transform(i).origin
			for copy in scatter.transforms.size():
				if place.distance_to(scatter.transforms[copy].origin) < 0.01:
					drawn[copy] = drawn.get(copy, 0) + 1
					if absf(node.multimesh.get_instance_custom_data(i).r - scatter.bark_brightness[copy]) > 0.001:
						wrong += 1
	assert_eq(wrong, 0, "each copy is drawn with its own brightness")
	assert_eq(drawn.values(), range(12).map(func(_i: int) -> int: return GenerateTrees.LOD_COUNT),
		"in each of its LODs")


func test_models_without_variation_carry_no_brightness() -> void:
	var scatter := _scatter(load(GRASS))
	await wait_physics_frames(2)
	assert_gt(_instances(scatter).size(), 0, "the grass is drawn")
	for node in _instances(scatter):
		assert_false(node.multimesh.use_custom_data)
	assert_eq(Array(scatter.bark_brightness).min(), 1.0)


# --- Rendered ---------------------------------------------------------------------


func test_the_bark_is_drawn_darker_in_every_lod_and_the_leaves_are_not() -> void:
	if DisplayServer.get_name() == "headless":
		pass_test("headless: the bark is rendered only with a display")
		return
	for scattered: bool in [false, true]:
		for lod in GenerateTrees.LOD_COUNT:
			var plain := await _bark_and_leaves(Vector2.ONE, scattered, lod)
			var dark := await _bark_and_leaves(Vector2(0.5, 0.5), scattered, lod)
			var what := "%s, LOD%d" % ["scattered" if scattered else "placed", lod]
			gut.p("%s: bark %.3f to %.3f, leaves %.3f to %.3f" % [what, plain.x, dark.x, plain.y, dark.y])
			assert_between(dark.x / plain.x, 0.5, 0.85, "%s: the bark is darker" % what)
			assert_almost_eq(dark.y / plain.y, 1.0, 0.01, "%s: the leaves are the same" % what)


## The mean luminance of an oak's trunk (x) and of its crown (y), with
## [param brightness_range] and only LOD [param lod] drawn, without wind.
func _bark_and_leaves(brightness_range: Vector2, scattered: bool, lod: int) -> Vector2:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(160, 160)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	viewport.add_child(ENVIRONMENT.instantiate())
	var model := _oak_with(brightness_range)
	var base := Vector3.ZERO
	var tree := model.instantiate() as Node3D
	var shown := (tree.get_node("CosmoTree_LOD%d" % lod) as MeshInstance3D).mesh
	var nodes: Array = []
	if scattered:
		tree.free()
		var scatter := _scatter(model, viewport, 1)
		await wait_physics_frames(2)
		base = scatter.transforms[0].origin
		nodes = _instances(scatter)
	else:
		viewport.add_child(tree)
		nodes = tree.find_children("*_LOD*", "MeshInstance3D", false, false)
	for node: GeometryInstance3D in nodes:
		var mesh: Mesh = (node as MultiMeshInstance3D).multimesh.mesh if scattered else (node as MeshInstance3D).mesh
		node.visible = mesh == shown
		node.visibility_range_begin = 0.0
		node.visibility_range_end = 0.0
	var leaves := shown.surface_get_material((shown as ArrayMesh).surface_find_by_name("foliage")) as ShaderMaterial
	var wind: Variant = leaves.get_shader_parameter(&"wind_strength")
	leaves.set_shader_parameter(&"wind_strength", 0.0)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	viewport.add_child(camera)
	camera.current = true
	var out := Vector2.ZERO
	for part in 2:
		# The trunk between its flare and the crown; the crown's middle.
		camera.size = 0.25 if part == 0 else 1.0
		camera.position = base + Vector3(0.0, 1.0 if part == 0 else 4.5, 12.0)
		await wait_process_frames(3)
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		image.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
		out[part] = image.get_pixel(0, 0).get_luminance()
	leaves.set_shader_parameter(&"wind_strength", wind)
	viewport.free()
	return out

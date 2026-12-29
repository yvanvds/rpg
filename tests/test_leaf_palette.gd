extends GutTest
## The leaf colours of the forests (#406; docs/design/trees-and-foliage.md,
## "Leaf colours"): a tree's place and its palette's seed give its colour, in
## drifts (LeafPalette, data/world/leaf_palettes.json), the same for a tree
## placed by itself (ProceduralTree sets the foliage shader's instance uniform)
## and for the copies Scatter draws (MultiMesh custom data), in every LOD. A
## tree without a palette, and a species that takes none, keep their own leaves.
##
## Without a renderer a MultiMesh keeps no custom data, so what is drawn is
## checked only with a display (xvfb-run, not --headless).

const OAK := preload("res://assets/trees/oak.scn")
const BUSH := preload("res://assets/trees/berry_bush.scn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
const LODS := 3
const PINNED := ["gold", "gold", "gold", "gold", "green", "gold", "gold", "green", "crimson", "gold"]
const SAMPLE := {
	"seed": 1, "drift_m": 30, "odd": 0.1, "differs": 0.5,
	"main": [{"name": "gold", "color": "#b8842a", "weight": 3}, {"name": "green", "color": "#6c7f3a", "weight": 1}],
	"uncommon": {"share": 0.1, "drift_m": 9, "colors": [{"name": "crimson", "color": "#8c2a2c", "weight": 1}]},
}


func _sample(changed := {}) -> LeafPalette:
	return LeafPalette.new(SAMPLE.merged(changed, true))


## Places 7 m apart over a square of [param side] trees.
func _grid(side: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for x in side:
		for z in side:
			out.append(Vector3(x * 7.0 - 900.0, 60.0, z * 7.0 - 2400.0))
	return out


func _names(palette: LeafPalette, places: Array[Vector3]) -> Array:
	return places.map(func(at: Vector3) -> String: return palette.name_at(at))


## What each LOD of [param model], placed by itself at [param place], is given.
func _placed(model: PackedScene, place: Vector3, palette: StringName) -> Array:
	var tree := model.instantiate() as ProceduralTree
	tree.leaf_palette = palette
	tree.position = place
	add_child(tree)
	var out := []
	for mesh: MeshInstance3D in tree.find_children("*_LOD*", "MeshInstance3D", false, false):
		out.append(mesh.get_instance_shader_parameter(&"leaf_color"))
	tree.free()
	return out


func _scatter(model: PackedScene, palette: StringName, parent: Node = self) -> Scatter:
	var terrain := Terrain.new()
	terrain.size = Vector2(80, 80)
	terrain.playable_area = Rect2(-40, -40, 80, 80)
	terrain.features_root = ^""
	var scatter := Scatter.new()
	scatter.models = [model]
	scatter.terrain = terrain
	scatter.area = Rect2(-30, -30, 60, 60)
	scatter.count = 12
	scatter.min_distance = 6.0
	scatter.leaf_palette = palette
	parent.add_child(terrain)
	parent.add_child(scatter)
	if parent == self:
		autofree(terrain)
		autofree(scatter)
	return scatter


func _instances(scatter: Scatter) -> Array[Node]:
	return scatter.find_children("*", "MultiMeshInstance3D", false, false)


# --- The palettes ---------------------------------------------------------------------


func test_every_forest_of_the_layout_and_every_region_of_the_open_land_has_a_palette() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/layout.json"))
	var forests: Array = layout.features.filter(func(each: Dictionary) -> bool: return each.type == "forest") \
			.map(func(each: Dictionary) -> String: return each.id)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LeafPalette.FILE))
	for id: String in forests:
		assert_has(data.palettes, id)
	# The trees outside the forests (#414) have the colours of their region, which can be those of a forest.
	var regions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/groves.json")).regions
	var whose := forests + regions.values().map(func(region: Dictionary) -> String: return region.palette)
	for id: String in whose:
		assert_has(data.palettes, id)
	for id: String in data.palettes:
		assert_has(whose, id.get_slice(".", 0), "%s is of a forest or a region" % id)
		var palette := LeafPalette.named(id)
		assert_between(palette.uncommon_share, 0.0, 1.0, id)
		assert_between(palette.odd, 0.0, 1.0, id)
		assert_gt(palette.drift, 0.0, id)
		for color in palette.main + palette.uncommon:
			assert_gt(LeafPalette.for_shader(color[1]).length(), 0.0, "%s: black would be no colour" % id)


func test_a_place_and_a_seed_give_one_colour() -> void:
	var places := _grid(20)
	var one := _sample()
	var again := _sample()
	var differ := 0
	for at in places:
		assert_eq(again.color_at(at), one.color_at(at), "after another load")
		assert_eq(one.color_at(at + Vector3.UP * 7.0), one.color_at(at), "however high it stands")
		if one.color_at(at) != one.color_at(at + Vector3(7.0, 0.0, 0.0)):
			differ += 1
	assert_gt(differ, 380, "no two trees are quite the same")
	assert_ne(_names(_sample({"seed": 2}), places), _names(one, places), "another seed, other drifts")
	# Pinned: another way to work them out would recolour the whole continent.
	var apart: Array[Vector3] = []
	for i in PINNED.size():
		apart.append(Vector3(i * 53.0 - 900.0, 0.0, 17.0 * i - 2400.0))
	assert_eq(_names(one, apart), PINNED)


func test_a_family_of_trees_can_have_colours_of_its_own_in_a_forest() -> void:
	assert_eq(LeafPalette.of(&"northfirs", "larch"), LeafPalette.named(&"northfirs.larch"))
	assert_eq(LeafPalette.of(&"northfirs", "fir"), LeafPalette.named(&"northfirs"), "or else those of the forest")
	assert_eq(LeafPalette.of(&"gloamwood", "duskleaf"), LeafPalette.named(&"gloamwood.duskleaf"))
	assert_eq(LeafPalette.of(&"elderwood", "larch"), LeafPalette.named(&"elderwood"), "which are not those of another")


func test_the_colours_come_in_drifts_with_odd_trees_and_in_their_shares() -> void:
	const SIDE := 100
	var names := _names(_sample(), _grid(SIDE))
	var counts := {}
	var alike := 0
	var alike_far := 0
	var pairs := 0
	for x in SIDE:
		for z in SIDE:
			var here: String = names[x * SIDE + z]
			counts[here] = counts.get(here, 0) + 1
			if z + 1 < SIDE and here != "crimson":
				pairs += 1
				alike += int(names[x * SIDE + z + 1] == here)
				alike_far += int(names[x * SIDE + (z + 50) % SIDE] == here)
	var share := func(color: String) -> float: return counts[color] / float(SIDE * SIDE)
	assert_almost_eq(share.call("crimson"), 0.1, 0.02, "one in ten is of a less natural colour")
	assert_almost_eq(share.call("gold"), 0.9 * 0.75, 0.08, "the main colours by their weights")
	assert_almost_eq(share.call("green"), 0.9 * 0.25, 0.08, "the main colours by their weights")
	gut.p("alike: neighbours %.2f, far apart %.2f" % [alike / float(pairs), alike_far / float(pairs)])
	assert_between(alike / float(pairs), 0.7, 0.95, "neighbours are often alike, but not always")
	assert_lt(alike_far / float(pairs), 0.62, "trees far apart are alike only by chance")


# --- The trees ------------------------------------------------------------------------


func test_a_placed_tree_has_its_places_colour_in_every_lod() -> void:
	var here := Vector3(3.0, 1.0, 4.0)
	var color := LeafPalette.for_shader(LeafPalette.named(&"elderwood").color_at(here))
	assert_eq(_placed(OAK, here, &"elderwood"), [color, color, color])
	assert_eq(_placed(OAK, here, &"elderwood"), [color, color, color], "after another load")
	assert_ne(_placed(OAK, here + Vector3.RIGHT * 9.0, &"elderwood")[0], color, "another place, another colour")


func test_scattered_trees_have_the_colours_of_placed_ones() -> void:
	var scatter := _scatter(OAK, &"elderwood")
	await wait_physics_frames(2)
	assert_eq(scatter.leaf_colors.size(), 12)
	for i in 12:
		var at := scatter.transforms[i].origin
		assert_eq(scatter.leaf_colors[i], ProceduralTree.leaf_color_at(at, &"elderwood"), "as if placed there by itself")
	var before := scatter.leaf_colors.duplicate()
	scatter.build()
	assert_eq(scatter.leaf_colors, before, "the same after a rebuild")
	if DisplayServer.get_name() == "headless":
		return
	var drawn := 0
	for node: MultiMeshInstance3D in _instances(scatter):
		for i in node.multimesh.instance_count:
			var data := node.multimesh.get_instance_custom_data(i)
			for copy in 12:
				if node.multimesh.get_instance_transform(i).origin.distance_to(scatter.transforms[copy].origin) < 0.01:
					drawn += 1
					assert_almost_eq(Vector3(data.g, data.b, data.a), before[copy], Vector3.ONE * 0.001)
					assert_almost_eq(data.r, scatter.bark_brightness[copy], 0.001, "and its own bark")
	assert_eq(drawn, 12 * LODS, "each copy in each of its LODs")


func test_without_a_palette_the_leaves_are_the_species_own() -> void:
	assert_eq(_placed(OAK, Vector3(3, 0, 4), &""), [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], "an oak outside a forest")
	var evergreen_tree := OAK.instantiate() as ProceduralTree
	evergreen_tree.takes_leaf_palette = false
	var evergreen := PackedScene.new()
	evergreen.pack(evergreen_tree)
	evergreen_tree.free()
	assert_eq(_placed(evergreen, Vector3(3, 0, 4), &"elderwood"), [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
		"a species that takes none, in a forest")
	var oaks := _scatter(OAK, &"")
	var bushes := _scatter(BUSH, &"elderwood")
	await wait_physics_frames(2)
	for scatter: Scatter in [oaks, bushes]:
		assert_eq(scatter.leaf_colors.size(), 12)
		for color in scatter.leaf_colors:
			assert_eq(color, Vector3.ZERO)
	for node: MultiMeshInstance3D in _instances(bushes):
		assert_false(node.multimesh.use_custom_data, "nothing of a bush varies")


# --- Drawn ----------------------------------------------------------------------------


func test_a_green_texture_is_drawn_in_the_trees_colour_in_every_lod() -> void:
	if DisplayServer.get_name() == "headless":
		pass_test("headless: the leaves are drawn only with a display")
		return
	var leaves := load("res://assets/trees/oak_leaves.tres") as ShaderMaterial
	var wind: Variant = leaves.get_shader_parameter(&"wind_strength")
	leaves.set_shader_parameter(&"wind_strength", 0.0)
	var placed_red := Vector3.ZERO
	for lod in LODS:
		var plain := await _crown(Vector3.ZERO, lod, false)
		assert_gt(plain.g, plain.r, "LOD%d: its own leaves are green" % lod)
		for scattered: bool in [false, true]:
			var what := "LOD%d, %s" % [lod, "scattered" if scattered else "placed"]
			var red := await _crown(LeafPalette.for_shader(Color("#8c2a2c")), lod, scattered)
			var blue := await _crown(LeafPalette.for_shader(Color("#36578f")), lod, scattered)
			gut.p("%s: own %s, crimson %s, blue %s" % [what, plain, red, blue])
			assert_gt(red.r, red.g * 1.5, "%s: crimson" % what)
			assert_gt(blue.b, blue.r * 1.3, "%s: blue" % what)
			if scattered:
				assert_almost_eq(Vector3(red.r, red.g, red.b), placed_red, Vector3.ONE * 0.02, "%s: as one placed by itself" % what)
			placed_red = Vector3(red.r, red.g, red.b)
	leaves.set_shader_parameter(&"wind_strength", wind)


## The mean colour of the middle of an oak's crown, in only LOD [param lod].
func _crown(color: Vector3, lod: int, scattered: bool) -> Color:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(96, 96)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	viewport.add_child(ENVIRONMENT.instantiate())
	var tree := OAK.instantiate() as ProceduralTree
	viewport.add_child(tree)
	for mesh: MeshInstance3D in tree.find_children("*_LOD*", "MeshInstance3D", false, false):
		mesh.visible = mesh.name.ends_with("LOD%d" % lod) and not scattered
		mesh.visibility_range_begin = 0.0
		mesh.visibility_range_end = 0.0
		mesh.set_instance_shader_parameter(&"leaf_color", color)
		if scattered and mesh.name.ends_with("LOD%d" % lod):
			var copies := MultiMesh.new()
			copies.transform_format = MultiMesh.TRANSFORM_3D
			copies.use_custom_data = true
			copies.mesh = mesh.mesh
			copies.instance_count = 1
			copies.set_instance_transform(0, mesh.transform)
			copies.set_instance_custom_data(0, Color(1.0, color.x, color.y, color.z))
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = copies
			viewport.add_child(instance)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.0
	viewport.add_child(camera)
	camera.position = Vector3(0.0, 4.5, 12.0)
	camera.current = true
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	image.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	viewport.free()
	return image.get_pixel(0, 0)

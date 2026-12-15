extends GutTest
## Scatter keeps a model's LODs (#98): each mesh's MultiMeshInstance3D gets
## the mesh's visibility range, cut at Scatter's own visibility_range, so
## only the LOD for the distance is drawn. A model without LODs is drawn as
## before. The procedural oak (assets/trees/oak.scn, #92) has three LODs
## that swap at 50 and 100 m.
##
## The rendered test counts the triangles drawn; it runs only with a display
## (xvfb-run, not --headless).

const GenerateTrees := preload("res://tools/generate_trees.gd")
const GRASS := "res://assets/kenney_survival_kit/grass.glb"

var _root: Node3D
var _terrain: Terrain


func before_each() -> void:
	_root = Node3D.new()
	add_child_autofree(_root)
	_terrain = Terrain.new()
	_terrain.size = Vector2(80, 80)
	_terrain.playable_area = Rect2(-40, -40, 80, 80)
	_terrain.features_root = ^""
	_root.add_child(_terrain)
	await wait_physics_frames(2)


func _scatter(model: PackedScene, range_limit := 0.0, count := 12) -> Scatter:
	var scatter := Scatter.new()
	scatter.models = [model]
	scatter.terrain = _terrain
	scatter.area = Rect2(-30, -30, 60, 60)
	scatter.count = count
	scatter.min_distance = 6.0
	scatter.visibility_range = range_limit
	scatter.cast_shadow = false
	_root.add_child(scatter)
	return scatter


func _instances(scatter: Scatter) -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	for node in scatter.find_children("*", "MultiMeshInstance3D", false, false):
		out.append(node)
	return out


## Whether [param node] is drawn with the camera [param distance] from the
## centre of its bounds, by Godot's rule (margins and fades aside).
func _drawn_at(node: MultiMeshInstance3D, distance: float) -> bool:
	return distance >= node.visibility_range_begin \
			and (node.visibility_range_end <= 0.0 or distance < node.visibility_range_end)


## The LOD index (0 to 2) whose mesh [param node] draws.
func _lod_of(node: MultiMeshInstance3D, tree: Node) -> int:
	for lod in GenerateTrees.LOD_COUNT:
		for mi: MeshInstance3D in tree.find_children("*_LOD%d" % lod, "MeshInstance3D", false, false):
			if mi.mesh == node.multimesh.mesh:
				return lod
	return -1


func _oak() -> PackedScene:
	return load(GenerateTrees.species()["oak"][0])


func test_a_model_with_lods_draws_only_the_lod_for_the_distance() -> void:
	var oak := _oak()
	var tree := oak.instantiate()
	var scatter := _scatter(oak)
	assert_eq(scatter.transforms.size(), 12, "all oaks placed")
	var instances := _instances(scatter)
	# Tiles: each holds one instance per LOD mesh, all sharing one box.
	var tiles := {}
	for node in instances:
		var lod := _lod_of(node, tree)
		assert_ne(lod, -1, "every instance draws one of the oak's LOD meshes")
		var key := node.custom_aabb
		if not tiles.has(key):
			tiles[key] = []
		tiles[key].append([node, lod])
	assert_gt(tiles.size(), 1, "the oaks are split into several tiles")
	for key: AABB in tiles:
		assert_ne(key.size, Vector3.ZERO, "a LOD tile has a shared box")
		assert_eq(tiles[key].size(), GenerateTrees.LOD_COUNT, "one instance per LOD in a tile")
		for distance in [5.0, 49.0, 51.0, 99.0, 101.0, 1000.0]:
			var drawn: Array[int] = []
			for pair in tiles[key]:
				if _drawn_at(pair[0], distance):
					drawn.append(pair[1])
			var expected := 0 if distance < 50.0 else (1 if distance < 100.0 else 2)
			assert_eq(drawn, [expected] as Array[int], "at %d m only LOD%d is drawn" % [distance, expected])
	# Each tile holds copies within lod_chunk_size of one another.
	for key: AABB in tiles:
		assert_lt(maxf(key.size.x, key.size.z), scatter.lod_chunk_size + 20.0,
				"a LOD tile is about lod_chunk_size wide, plus a crown")
	var copies := 0
	for key: AABB in tiles:
		copies += (tiles[key][0][0] as MultiMeshInstance3D).multimesh.instance_count
	assert_eq(copies, scatter.transforms.size(), "every oak drawn in one tile")
	var inside := 0
	for xform in scatter.transforms:
		for key: AABB in tiles:
			if key.has_point(xform.origin + Vector3.UP):
				inside += 1
				break
	assert_eq(inside, scatter.transforms.size(), "every oak lies in a tile's box")
	tree.free()


func test_scatters_own_range_cuts_the_lods() -> void:
	var oak := _oak()
	var tree := oak.instantiate()
	var scatter := _scatter(oak, 80.0)
	for node in _instances(scatter):
		var lod := _lod_of(node, tree)
		assert_ne(lod, 2, "LOD2 starts at 100 m, past the 80 m range: never built")
		if lod == 1:
			assert_eq(node.visibility_range_begin, 50.0)
			assert_eq(node.visibility_range_end, 80.0, "LOD1 ends at the scatter's range")
			assert_eq(node.visibility_range_end_margin, 0.0)
		elif lod == 0:
			assert_eq(node.visibility_range_end, 50.0, "LOD0 keeps its own, nearer end")
	tree.free()


func test_a_model_without_lods_is_drawn_as_before() -> void:
	var grass: PackedScene = load(GRASS)
	for range_limit in [0.0, 40.0]:
		var scatter := _scatter(grass, range_limit)
		var instances := _instances(scatter)
		assert_gt(instances.size(), 0, "the grass is drawn")
		var copies := 0
		for node in instances:
			assert_eq(node.visibility_range_begin, 0.0)
			assert_eq(node.visibility_range_end, range_limit, "the scatter's own range only")
			assert_eq(node.custom_aabb, AABB(), "no shared tile box")
			copies += node.multimesh.instance_count
		var meshes := instances.size() / maxi(1, _tile_count(scatter, scatter.chunk_size))
		assert_eq(copies, scatter.transforms.size() * meshes, "every copy drawn once per mesh")
		assert_eq(instances.size() % _tile_count(scatter, scatter.chunk_size), 0,
				"tiled by chunk_size, not lod_chunk_size")
		scatter.free()


func _tile_count(scatter: Scatter, size: float) -> int:
	var tiles := {}
	for xform in scatter.transforms:
		tiles[Vector2i(floori(xform.origin.x / size), floori(xform.origin.z / size))] = true
	return tiles.size()


func test_only_the_lod_for_the_distance_is_rendered() -> void:
	if DisplayServer.get_name() == "headless":
		pass_test("headless: triangles are counted only with a display")
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 320)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(viewport)
	var oak := _oak()
	var scatter := Scatter.new()
	scatter.models = [oak]
	scatter.terrain = _terrain
	scatter.area = Rect2(-3, -3, 6, 6)
	scatter.count = 1
	scatter.cast_shadow = false
	viewport.add_child(scatter)
	await wait_physics_frames(2)
	assert_eq(scatter.transforms.size(), 1, "one oak placed")
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.position = Vector3(0, 6, 22)
	camera.look_at(Vector3(0, 4, 0))
	camera.current = true

	var with_tree := await _primitives(viewport)
	scatter.visible = false
	var without := await _primitives(viewport)
	var tree := oak.instantiate()
	var lods := GenerateTrees.lod_triangles(tree)
	tree.free()
	var drawn := with_tree - without
	gut.p("triangles drawn for one oak: %d (LODs %s)" % [drawn, lods])
	assert_eq(drawn, lods[0], "close up only LOD0 is drawn, not every LOD")
	camera.position = Vector3(0, 6, 140)
	scatter.visible = true
	var far := await _primitives(viewport) - without
	gut.p("triangles drawn for one oak 140 m away: %d" % far)
	assert_eq(far, lods[2], "far off only LOD2 is drawn")


func _primitives(viewport: SubViewport) -> int:
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	return RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
